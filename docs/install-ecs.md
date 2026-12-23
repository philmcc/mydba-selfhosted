# Install on Amazon ECS

These files have been checked for correct structure but have not been deployed to AWS by us. Treat the first deployment as a test, in a non-production account or VPC.

How to run MyDBA on Amazon ECS with Fargate, from the CloudFormation template or the
task definition, against a PostgreSQL database you provide, how to check that it is
working, and how to remove it again.

The files are in `deploy/ecs/`:

- `mydba-ecs.cloudformation.yaml`: a CloudFormation template that creates an ECS
  cluster, one Fargate service running one MyDBA task, its security group, its two IAM
  roles and a CloudWatch Logs log group. It creates no load balancer, no database and
  no secret.
- `parameters.example.json`: the template's parameters, to copy and edit.
- `task-definition.json`: the same task definition on its own, for people who do not
  use CloudFormation.

## What you need

- **An AWS account** where you may create IAM roles, ECS clusters and services,
  security groups and CloudWatch Logs log groups.
- **The AWS CLI version 2 with the Session Manager plugin** on the machine you type
  commands on. ECS Exec, which runs `mydba-selfcheck` and `mydba-admin` inside the
  task, does not work without the plugin. Your own IAM user or role needs, besides
  the permissions to create the resources above, `ecs:TagResource` (the service is
  created with a tag) and `ecs:ExecuteCommand`.
- **A stats database** that meets the [requirements](requirements.md#stats-database):
  PostgreSQL 14 to 18 (Amazon RDS for PostgreSQL, Aurora PostgreSQL or any other
  PostgreSQL the task can reach), a database used by MyDBA alone, and a role that owns
  it and has CREATEROLE. It does not need to be a superuser; the RDS master user can
  create it. Have the host name, port, database name and role name to hand, and the
  ID of the database's security group.
- **Two Secrets Manager secrets**, each holding one value as plain text (not a JSON
  key/value pair): the stats database role's password, and the first administrator's
  password (at least 12 characters). Step 1 creates them.
- **A VPC with private subnets** for the task. From those subnets the task must reach:
  the image registry (the MyDBA image is on the GitHub container registry, which has
  no VPC endpoint, so through a NAT gateway; or copy the image into your own Amazon
  ECR repository and reach ECR through its VPC endpoints), Secrets Manager, CloudWatch
  Logs and, for ECS Exec, Systems Manager (`ssmmessages`), through a NAT gateway or
  interface VPC endpoints; and the stats database and the servers you will monitor.
- **An internal load balancer, or the security group of whatever your users connect
  through.** Only that security group may reach MyDBA's port. See
  [Reaching MyDBA through a load balancer](#reaching-mydba-through-a-load-balancer).
- **This folder**: the MyDBA documentation and deployment files. The commands below
  are typed from the folder that holds `docs/` and `deploy/`.

Before you start, know the limits this installation has:

- **One MyDBA task per stats database, never two at once.** Every start rotates the
  passwords of the database logins MyDBA's own programs use, so two tasks starting
  on the same stats database lock each other out. The template runs exactly one task
  (`DesiredCount: 1`) and, during a deployment, stops the old task before it starts
  the new one (`MinimumHealthyPercent: 0`, `MaximumPercent: 100`). **Never raise
  these three values, and never add auto scaling to the service.** The cost is a short
  outage on every deployment while the new task starts.
- **The stats database holds nothing else.**
- **Never expose MyDBA's port to the internet.** The task gets no public IP address
  (`AssignPublicIp: DISABLED`) and its security group admits port 8080 from one
  security group only, never from `0.0.0.0/0`. Keep any load balancer in front of it
  internal.
- **Without a licence MyDBA monitors one database on one server.** The dashboard
  works and collection starts; an invalid licence collects nothing. On an image with connected licensing, open **Settings → License** and
  [connect your installation](licensing.md#connecting-to-mydbadev) to monitor all databases on one server for free.
  To monitor additional servers, connect a licence that covers them. A licence is a signed file checked offline. Nothing read from your
  databases is sent to mydba.dev: an installation that is not connected makes one small
  call a day carrying its installation ID, version, whether it is connected and a random
  secret (`MYDBA_REGISTRATION=off` switches it off), and a connected one fetches its
  licence once a day, carrying its installation ID and version, a token that identifies
  the connection, and four counts (monitored servers, replicas, databases and users);
  never host names, database names, queries, query text or metrics
  ([Configuration](configuration.md#the-connection-to-mydbadev)).
- **AI works only with your own provider key**, entered in Settings, AI
  ([AI](ai.md#setting-it-up)).

**What a task replacement loses.** Fargate gives each task new, empty storage, and
every deployment, restart or failed health check replaces the task. Nothing MyDBA
needs is lost: users, settings, stored passwords, the installation ID and all
history are in the stats database. The one thing in the container's own storage is
the built-in collector's previous `pg_stat_statements` counters, so after a
replacement the per-query statistics miss the interval since the last collection.
The template mounts no volume for that.

## Steps

1. Create the two secrets. Each `read` asks for a password without showing it; it
   goes into a file in a temporary directory only you can open (never this folder),
   is stored, and the directory is removed, also if a command fails or the shell
   exits, so the password is never on a command line, in your shell history or left
   on disk. The commands run in a subshell (the parentheses), so the password and
   the clean-up do not stay in your shell. They work in bash and zsh. Note the ARN
   each command prints.

   ```bash manual
   (
     secret_directory="$(mktemp -d)"
     chmod 700 "$secret_directory"
     trap 'rm -rf "$secret_directory"' EXIT
     printf 'Stats database password: '; read -rs secret_value; echo
     printf '%s' "$secret_value" > "$secret_directory/stats-db-password.txt"
     aws secretsmanager create-secret --name mydba/stats-db-password \
         --secret-string "file://$secret_directory/stats-db-password.txt" --query ARN --output text
     printf 'First administrator password: '; read -rs secret_value; echo
     printf '%s' "$secret_value" > "$secret_directory/admin-password.txt"
     aws secretsmanager create-secret --name mydba/admin-password \
         --secret-string "file://$secret_directory/admin-password.txt" --query ARN --output text
   )
   ```

   If a secret is encrypted with your own KMS key instead of the AWS managed key, add
   `kms:Decrypt` on that key to the template's `TaskExecutionRole`.

2. Copy the example parameters and edit the copy:

   ```bash manual
   cp deploy/ecs/parameters.example.json my-parameters.json
   ```

   | Parameter | What to put |
   |---|---|
   | `Image` | Leave as it is: the MyDBA image with its version. Change it to upgrade ([Upgrading](upgrading.md#steps)). |
   | `VpcId`, `PrivateSubnetIds` | Your VPC and its private subnets, comma-separated. |
   | `AllowedIngressSecurityGroupId` | The security group of your internal load balancer (or of what your users connect through). The only source allowed to reach port 8080. |
   | `PublicBaseUrl` | The address your users type, for example `https://mydba.example.com` (`PUBLIC_BASE_URL`). |
   | `StatsDatabaseHost`, `StatsDatabasePort`, `StatsDatabaseName`, `StatsDatabaseUser` | The stats database server's host name (for RDS, the instance or cluster endpoint), port, database and role. |
   | `StatsDatabasePasswordSecretArn` | The full ARN of the first secret, as step 1 printed it. |
   | `StatsDatabaseSecurityGroupId` | The stats database's security group. The stack adds one rule to it, letting the MyDBA task reach the database's port, and removes that rule when it is deleted. Remove the line to manage that rule yourself; then add it before the task starts, using the `SecurityGroupId` output. |
   | `StatsDatabaseSslMode` | `require` (the default here) encrypts the connection without checking the server's certificate. For `verify-full`, see [TLS to an RDS stats database](#tls-to-an-rds-stats-database). |
   | `AdminEmail` | The first administrator's email address. |
   | `AdminPasswordSecretArn` | The full ARN of the second secret. Required when you create the stack: the first start stops without it. |
   | `AdoptExistingRoles` | Leave `false`. Set it to `true` only for a first start over roles a removed MyDBA installation left on the server, or a restore's preparation start ([Backup and restore](backup-and-restore.md#on-amazon-ecs)), and back to `false` afterwards. |
   | `EnableExecuteCommand` | Leave `true`: `mydba-selfcheck` and `mydba-admin` need ECS Exec. |

   The template has two more parameters with defaults you can leave:
   `StatsDatabaseSslRootCert` and `SelfMonitorStatsDatabase`.
   Every setting is described in [Configuration](configuration.md).

3. Create the stack and wait for it. It creates IAM roles, hence
   `--capabilities CAPABILITY_IAM`. The first start creates MyDBA's tables in the stats
   database, so allow ten minutes.

   ```bash manual
   aws cloudformation create-stack --stack-name mydba \
       --template-body file://deploy/ecs/mydba-ecs.cloudformation.yaml \
       --parameters file://my-parameters.json \
       --capabilities CAPABILITY_IAM
   aws cloudformation wait stack-create-complete --stack-name mydba
   ```

   ECS replaces a task whose health check keeps failing, and MyDBA answers its health
   check only once every database migration has been applied. The health check asks
   for `/livez`, which the web server answers alone: a stats database that is away for
   a while does not get the task replaced (each replacement would start again against
   a database that is still away). The template allows ten
   minutes for that on every start: failures in the first 300 seconds do not count,
   then 10 failures in a row, 30 seconds apart, mark the task unhealthy
   (300 + 30 × 10 = 600 seconds). If a first start or an upgrade on a slow or large
   stats database needs longer, the task is replaced part-way and starts again; each
   migration is applied whole or not at all, so the next start carries on where the
   last one stopped, but after three failed tasks the deployment is stopped. To allow
   longer, raise `Interval` under `HealthCheck` in the template (60 gives
   300 + 60 × 10 = 900 seconds) and update the stack.

   If the wait fails, `aws cloudformation describe-stack-events --stack-name mydba`
   names the resource that failed, and the task's log (see
   [Check it worked](#check-it-worked)) ends with a line containing `FATAL:` that says what
   to change ([The container will not start](troubleshooting.md#the-container-will-not-start)).

4. Put a load balancer in front of it
   ([Reaching MyDBA through a load balancer](#reaching-mydba-through-a-load-balancer)),
   then sign in.

5. After you have signed in, stop passing the administrator's password: set
   `AdminPasswordSecretArn` to an empty value (`""`) in `my-parameters.json`, update
   the stack, then delete the secret. It is read only on the first start, and the
   password is stored in the stats database. The update replaces the task once.

   ```bash manual
   aws cloudformation update-stack --stack-name mydba \
       --template-body file://deploy/ecs/mydba-ecs.cloudformation.yaml \
       --parameters file://my-parameters.json \
       --capabilities CAPABILITY_IAM
   aws cloudformation wait stack-update-complete --stack-name mydba
   aws secretsmanager delete-secret --secret-id mydba/admin-password
   ```

   Change any other setting the same way: edit `my-parameters.json` and update the
   stack.

### Reaching MyDBA through a load balancer

The template creates no load balancer. Use an **internal** Application Load Balancer
of your own, whose security group is `AllowedIngressSecurityGroupId`, with a listener
on HTTPS port 443 that uses your certificate and forwards to a target group with
these settings:

| Setting | Value |
|---|---|
| Target type | IP addresses (Fargate tasks are registered by IP) |
| Protocol and port | HTTP, 8080 |
| VPC | The VPC in `VpcId` |
| Health check | HTTP, path `/livez`, success code `200` |
| Deregistration delay | 30 seconds (the task is given 30 seconds to stop) |

Then attach the target group to the service by adding these lines to the `Service`
resource's `Properties` in your copy of `mydba-ecs.cloudformation.yaml`, with your
target group's ARN, and update the stack as in step 5:

```yaml
      LoadBalancers:
        - ContainerName: mydba
          ContainerPort: 8080
          TargetGroupArn: arn:aws:elasticloadbalancing:eu-west-1:123456789012:targetgroup/mydba/0123456789abcdef
      HealthCheckGracePeriodSeconds: 600
```

`HealthCheckGracePeriodSeconds: 600` makes ECS ignore the load balancer's failing
health checks for the first ten minutes of each task, while migrations run, matching
the container health check. Add it together with `LoadBalancers`: ECS accepts it only
on a service with a load balancer, which is why the template does not set it.

Set `PublicBaseUrl` to the address your users type to reach the load balancer.

### TLS to an RDS stats database

With `StatsDatabaseSslMode` `require`, the connection to the stats database is
encrypted but the server's certificate is not checked. To check it (`verify-full`),
MyDBA needs the certificate authority that signed the server's certificate as a file
inside the container ([TLS to the stats database](configuration.md#tls-to-the-stats-database)).

The MyDBA image does not contain the Amazon RDS certificate authorities: it carries
only the operating system's list of public certificate authorities, which has no
RDS certificate authority in it. A Fargate task has no simple way to mount a single
file, so build an image of your own from the MyDBA image with the RDS bundle in it.
Download the RDS certificate bundle for all AWS Regions, `global-bundle.pem` (the
Amazon RDS documentation on SSL/TLS connections says where), and put it next to this
Dockerfile:

```dockerfile
FROM ghcr.io/philmcc/mydba:1.6.0
COPY global-bundle.pem /etc/mydba/tls/rds-global-bundle.pem
RUN chmod 644 /etc/mydba/tls/rds-global-bundle.pem
```

Build it and push it to an Amazon ECR repository of yours (with the same version tag),
then set these parameters and update the stack:

| Parameter | Value |
|---|---|
| `Image` | Your image in ECR. |
| `StatsDatabaseSslMode` | `verify-full` |
| `StatsDatabaseSslRootCert` | `/etc/mydba/tls/rds-global-bundle.pem` |
| `StatsDatabaseHost` | The RDS endpoint name itself, not another DNS name for it (`verify-full` checks the name). |
| `SelfMonitorStatsDatabase` | `false`. Monitoring the stats database itself does not use this CA file in this version, so with `verify-full` that connection fails its certificate check ([TLS to the stats database](configuration.md#tls-to-the-stats-database)). |

Rebuild your image for every MyDBA upgrade.

### Collecting logs and metrics from RDS or Aurora

To read an RDS or Aurora server's logs and CloudWatch metrics with the task's own
role instead of stored access keys, uncomment the `rds-and-cloudwatch-collection`
block under `TaskRole` in the template (it is the policy from the collector's AWS
set-up guide: `rds:DescribeDBLogFiles`, `rds:DownloadDBLogFilePortion`,
`rds:DescribeDBClusters` for Aurora cluster endpoints, and `cloudwatch:GetMetricData`),
narrow its `Resource` lines to your instances, and update the stack. Then add the
server in MyDBA without AWS access keys: in the servers file, give it an `aws` block
([Amazon RDS and Aurora](servers-file.md#amazon-rds-and-aurora)); in the web interface,
set up its RDS log collection and leave the key fields empty. CloudWatch metrics then
use the task role too, even for a servers-file entry with `log_collection: false`. A
server with neither keys nor one of those settings gets no CloudWatch metrics, and the
collector logs `cloudwatch_skipped_no_aws_credentials` once for it.

### Without CloudFormation

`task-definition.json` is the same task definition. Replace every `REPLACE_WITH_…`
value and the example values, create the two roles yourself (the template's
`TaskExecutionRole` and `TaskRole` show what each needs), create its log group first
(ECS does not create it: the execution role has no permission to),

```bash manual
aws logs create-log-group --log-group-name /mydba/mydba
aws logs put-retention-policy --log-group-name /mydba/mydba --retention-in-days 30
```

register it with
`aws ecs register-task-definition --cli-input-json file://task-definition.json`, and
create a Fargate service with a desired count of 1, a minimum healthy percent of 0, a
maximum percent of 100, no public IP address, `--enable-execute-command`, and a
security group that admits port 8080 from your load balancer's security group only.
Remove the `ADMIN_PASSWORD` secret from the task definition after the first sign-in.

## Check it worked

Find the cluster, the service and the running task:

```bash manual
CLUSTER=$(aws cloudformation describe-stacks --stack-name mydba \
    --query "Stacks[0].Outputs[?OutputKey=='ClusterName'].OutputValue" --output text)
SERVICE=$(aws cloudformation describe-stacks --stack-name mydba \
    --query "Stacks[0].Outputs[?OutputKey=='ServiceName'].OutputValue" --output text)
TASK=$(aws ecs list-tasks --cluster "$CLUSTER" --service-name "$SERVICE" \
    --desired-status RUNNING --query 'taskArns[0]' --output text)
aws ecs describe-tasks --cluster "$CLUSTER" --tasks "$TASK" \
    --query 'tasks[0].{status: lastStatus, health: healthStatus}'
```

`"health": "HEALTHY"` means the task's health check answers: MyDBA has finished
starting and its web server answers. It does not check the stats database (so that
an outage there does not replace the task). Ask MyDBA for its full health report
through ECS Exec:

```bash manual
aws ecs execute-command --cluster "$CLUSTER" --task "$TASK" --container mydba \
    --interactive --command "mydba-selfcheck"
```

`"healthy": true` means the stats database, the migrations, every program in the
container, the web interface and the collector all answered. Until a licence is
installed the `licence` check is `ok` and says `no licence: one database on one server`
([Without a licence](licensing.md#without-a-licence)). `installation_id` is
this installation's ID: a paid licence is issued for it
([Your installation ID](licensing.md#your-installation-id)). The container also
prints it in its log on every start:

```bash manual
LOG_GROUP=$(aws cloudformation describe-stacks --stack-name mydba \
    --query "Stacks[0].Outputs[?OutputKey=='LogGroupName'].OutputValue" --output text)
aws logs tail "$LOG_GROUP" --since 1h | grep 'installation ID'
```

CloudFormation names the log group; the stack's `LogGroupName` output gives the name.
Then open the address in
`PublicBaseUrl` and sign in with `AdminEmail` and the administrator's password.
Continue with [First steps](first-steps.md#add-your-first-server).

## Undo it

**Remove MyDBA from AWS.** Note the log group's name first (`LOG_GROUP` in
[Check it worked](#check-it-worked)): the stack's outputs go with it. Deleting the stack removes the service, the task, the
cluster, the security group, the two roles and the rule it added to the stats
database's security group. If you added `LoadBalancers` to the service, delete the
load balancer and its target group yourself afterwards.

```bash manual
aws cloudformation delete-stack --stack-name mydba
aws cloudformation wait stack-delete-complete --stack-name mydba
```

These remain, and are yours to keep or delete:

- **The stats database**, with all of MyDBA's history, users, settings and stored
  passwords. A new stack pointed at it, with the same stack name or another, starts
  with the same installation ID, users and servers. To remove MyDBA completely, back it up first if you may want it again
  ([Backup and restore](backup-and-restore.md#steps)), then delete the database and
  the roles MyDBA created as in [Install with Docker Compose](install-docker-compose.md#undo-it).
- **The secrets.** Delete them when nothing needs them (the administrator's secret
  only if step 5 has not already deleted it):

  ```bash manual
  aws secretsmanager delete-secret --secret-id mydba/stats-db-password
  aws secretsmanager delete-secret --secret-id mydba/admin-password
  ```

- **The log group**, kept on purpose so the logs survive the stack. It does not stop
  you creating a stack with the same name again: each stack's log group gets its own
  name. Delete it with the command below; in a new shell, set `LOG_GROUP` first to the
  name you noted (the command refuses to run with it empty):

  ```bash manual
  aws logs delete-log-group --log-group-name "${LOG_GROUP:?LOG_GROUP is empty: set it to the name you noted before deleting the stack}"
  ```

- **Your own image in ECR**, if you built one for TLS.

## Recovering a password

If nobody can sign in, set a new password for a user from inside the running task.
With `CLUSTER` and `TASK` set as in [Check it worked](#check-it-worked):

```bash manual
aws ecs execute-command --cluster "$CLUSTER" --task "$TASK" --container mydba \
    --interactive --command "mydba-admin reset-password admin@example.com"
```

Replace `admin@example.com` with the user's email address. It asks for the new
password twice. Use it once within 15 minutes. Disabled users require explicit
`--enable` ([Locked out](troubleshooting.md#locked-out)).
