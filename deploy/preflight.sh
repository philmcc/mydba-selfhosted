#!/usr/bin/env bash
#
# preflight.sh — checks, before MyDBA is installed, that the machine, the stats
# database and the target platform are ready. It changes nothing: it only reads.
#
# Usage:
#   deploy/preflight.sh <docker-compose|kubernetes|ecs>
#
# Reads from the environment:
#   STATS_DB_HOST, STATS_DB_NAME, STATS_DB_USER, STATS_DB_PASSWORD   required
#   STATS_DB_PORT        default 5432
#   STATS_DB_SSLMODE     default prefer (verify-ca/verify-full are checked here with
#                        require: the certificate is checked by MyDBA's first start)
#   MYDBA_PORT           docker-compose and kubernetes: the port people (or a
#                        port-forward) will use on this machine, default 8080
#   MYDBA_NAMESPACE      kubernetes: the namespace MyDBA will be installed in. It
#                        must exist already: the check pod runs there, never elsewhere
#   STATS_DB_NETWORK     docker-compose, optional: run the check on this Docker
#                        network (only when MyDBA's container is attached to it too)
#
# How the stats database is reached: as MyDBA will reach it. docker-compose runs
# psql in a throwaway container of the MyDBA image; kubernetes runs it in a
# throwaway pod; ecs runs it from this machine (psql, or Docker if psql is absent).
# The password is passed through the environment or standard input, never as an
# argument, and is never printed.
#
# Output: one line per check, "ok <name> (<detail>)" or "FAIL <name>: <what to do>".
# The two conditions that must stop the install print a line starting "STOP:":
#   a database that holds other data (any object that does not belong to an
#   extension, in any schema but PostgreSQL's own), and a server that already has a
#   role MyDBA would take over (MyDBA creates, grants to and sets passwords on its
#   roles, which are shared by every database on the server).
# Exit: 0 every check passed; 1 a check failed; 2 a STOP (never install there: ask the
# human for an empty database, or a server without those roles).
set -uo pipefail

readonly PREFLIGHT_IMAGE_REFERENCE='ghcr.io/philmcc/mydba:1.7.0'
readonly PREFLIGHT_STOP_LINE='STOP: this database holds other data. Ask the human for an empty database.'
readonly PREFLIGHT_ROLES_STOP_LINE='STOP: this server already has roles MyDBA would take over. Ask the human for a PostgreSQL server without them.'
# Every role MyDBA's first start creates or alters. MyDBA's own tests check that this
# list matches the roles the image creates.
readonly PREFLIGHT_MYDBA_ROLES="'ai_service','authenticated','authenticator','collector_role','collector_writer','executor_api','mcp_service','mydba_auth','mydba_servers_file','mydba_statsdb_monitor','web_anon','webhook_service'"

preflight_failure_count=0
preflight_stop_required=0

preflight_ok() { echo "ok $1 ($2)"; }
preflight_fail() { preflight_failure_count=$((preflight_failure_count + 1)); echo "FAIL $1: $2"; }

preflight_usage() {
    echo "usage: deploy/preflight.sh <docker-compose|kubernetes|ecs>" >&2
    exit 64
}

# --- the machine --------------------------------------------------------------

preflight_check_container_runtime() {
    local install_method="$1" client_version compose_version server_version
    case "$install_method" in
        docker-compose)
            if ! command -v docker > /dev/null 2>&1; then
                preflight_fail container-runtime "install Docker Engine with Docker Compose version 2 (docs/requirements.md)"; return
            fi
            client_version="$(docker --version 2>/dev/null)"
            if ! compose_version="$(docker compose version --short 2>/dev/null)"; then
                preflight_fail container-runtime "the docker compose command is missing; install Docker Compose version 2"; return
            fi
            case "$compose_version" in
                v1.*|1.*) preflight_fail container-runtime "Docker Compose $compose_version is too old; install Docker Compose version 2"; return ;;
            esac
            if ! docker info > /dev/null 2>&1; then
                preflight_fail container-runtime "the Docker daemon does not answer; start Docker, or run as a user allowed to use it"; return
            fi
            preflight_ok container-runtime "$client_version; Compose $compose_version" ;;
        kubernetes)
            if ! command -v kubectl > /dev/null 2>&1; then
                preflight_fail container-runtime "install kubectl and configure access to the cluster"; return
            fi
            if ! server_version="$(kubectl version 2>/dev/null | sed -n 's/^Server Version: //p')" || [ -z "$server_version" ]; then
                preflight_fail container-runtime "kubectl cannot reach the cluster; check the current context (kubectl config current-context)"; return
            fi
            preflight_ok container-runtime "Kubernetes $server_version" ;;
        ecs)
            if ! command -v aws > /dev/null 2>&1; then
                preflight_fail container-runtime "install the AWS CLI version 2"; return
            fi
            client_version="$(aws --version 2>&1 | head -n 1)"
            case "$client_version" in
                aws-cli/2.*) ;;
                *) preflight_fail container-runtime "the AWS CLI version 2 is needed (found: $client_version)"; return ;;
            esac
            if ! command -v session-manager-plugin > /dev/null 2>&1; then
                preflight_fail container-runtime "install the AWS Session Manager plugin: ECS Exec needs it for mydba-selfcheck and mydba-admin"; return
            fi
            preflight_ok container-runtime "$client_version" ;;
    esac
}

preflight_check_jq() {
    if command -v jq > /dev/null 2>&1; then
        preflight_ok jq "$(jq --version 2>/dev/null)"
    else
        preflight_fail jq "install jq on this machine: the checks after the install read mydba-selfcheck's JSON with it"
    fi
}

preflight_check_settings() {
    local missing_names="" setting_name
    for setting_name in STATS_DB_HOST STATS_DB_NAME STATS_DB_USER STATS_DB_PASSWORD; do
        [ -n "${!setting_name:-}" ] || missing_names="$missing_names $setting_name"
    done
    if [ "$1" = kubernetes ] && [ -z "${MYDBA_NAMESPACE:-}" ]; then missing_names="$missing_names MYDBA_NAMESPACE"; fi
    if [ -n "$missing_names" ]; then
        preflight_fail settings "set${missing_names} in this shell (export them), then run this again"
        return 1
    fi
    preflight_ok settings "stats database $STATS_DB_USER@$STATS_DB_HOST:${STATS_DB_PORT:-5432}/$STATS_DB_NAME"
}

# A port is in use when something on this machine accepts a connection on it.
preflight_check_port() {
    local chosen_port="${MYDBA_PORT:-8080}"
    case "$chosen_port" in ''|*[!0-9]*) preflight_fail port "MYDBA_PORT must be a port number"; return ;; esac
    if (exec 3<> "/dev/tcp/127.0.0.1/$chosen_port") 2>/dev/null; then
        preflight_fail port "port $chosen_port on 127.0.0.1 is already in use; choose another and set MYDBA_PORT"
    else
        preflight_ok port "127.0.0.1:$chosen_port is free"
    fi
}

# The check pod runs in MyDBA's own namespace and nowhere else, so it must exist first.
preflight_check_kubernetes_namespace() {
    if kubectl get namespace "$MYDBA_NAMESPACE" > /dev/null 2>&1; then
        preflight_ok kubernetes-namespace "$MYDBA_NAMESPACE exists"
    else
        preflight_fail kubernetes-namespace "the namespace $MYDBA_NAMESPACE does not exist (or you may not read it); create it first: kubectl create namespace $MYDBA_NAMESPACE"
        return 1
    fi
}

preflight_check_kubernetes_permissions() {
    local answer
    answer="$(kubectl auth can-i create deployments -n "$MYDBA_NAMESPACE" 2>/dev/null)"
    if [ "$answer" = "yes" ]; then
        preflight_ok kubernetes-permissions "may create deployments in $MYDBA_NAMESPACE"
    else
        preflight_fail kubernetes-permissions "kubectl auth can-i create deployments -n $MYDBA_NAMESPACE says '${answer:-no}'; ask the human for access to that namespace"
    fi
}

preflight_check_aws_identity() {
    local account_id
    if account_id="$(aws sts get-caller-identity --query Account --output text 2>/dev/null)" && [ -n "$account_id" ]; then
        preflight_ok aws-identity "account $account_id"
    else
        preflight_fail aws-identity "aws sts get-caller-identity failed; configure AWS credentials for the account MyDBA goes into"
    fi
}

# --- the stats database -------------------------------------------------------

# One round trip: key=value lines the checks below read.
preflight_database_query() {
    # Objects that are not PostgreSQL's own and do not belong to an extension: relations
    # of every kind but indexes and TOAST, functions and procedures, and types (other
    # than array types and the row types of the relations already counted).
    cat <<SQL
WITH candidate_objects AS (
    SELECT c.relnamespace AS namespace_oid, c.relname::text AS object_name, 'pg_class'::regclass AS catalog_oid, c.oid AS object_oid,
           CASE c.relkind WHEN 'r' THEN 'table' WHEN 'p' THEN 'partitioned table' WHEN 'v' THEN 'view'
                          WHEN 'm' THEN 'materialized view' WHEN 'f' THEN 'foreign table' WHEN 'S' THEN 'sequence'
                          ELSE 'composite type' END AS kind
    FROM pg_class c WHERE c.relkind IN ('r', 'p', 'v', 'm', 'f', 'S', 'c')
    UNION ALL
    SELECT p.pronamespace, p.proname::text, 'pg_proc'::regclass, p.oid,
           CASE p.prokind WHEN 'p' THEN 'procedure' WHEN 'a' THEN 'aggregate' ELSE 'function' END
    FROM pg_proc p
    UNION ALL
    SELECT t.typnamespace, t.typname::text, 'pg_type'::regclass, t.oid, 'type'
    FROM pg_type t
    WHERE t.typrelid = 0 AND NOT EXISTS (SELECT 1 FROM pg_type element_type WHERE element_type.typarray = t.oid)
), preflight_other_objects AS (
SELECT n.nspname::text AS schema_name, o.object_name, o.kind
FROM candidate_objects o JOIN pg_namespace n ON n.oid = o.namespace_oid
WHERE n.nspname NOT IN ('pg_catalog', 'information_schema')
  AND n.nspname NOT LIKE 'pg\_toast%' AND n.nspname NOT LIKE 'pg\_temp\_%'
  AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid = o.catalog_oid AND d.objid = o.object_oid AND d.deptype = 'e')
  AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid = 'pg_namespace'::regclass AND d.objid = o.namespace_oid AND d.deptype = 'e')
)
SELECT 'server_version_num=' || current_setting('server_version_num')
UNION ALL SELECT 'is_mydba_database=' || (to_regclass('public.self_hosted_config') IS NOT NULL)::text
UNION ALL SELECT 'other_object_count=' || count(*) FROM preflight_other_objects
UNION ALL SELECT 'other_objects_sample=' || coalesce(string_agg(description, ', '), '')
    FROM (SELECT kind || ' ' || quote_ident(schema_name) || '.' || quote_ident(object_name) AS description
          FROM preflight_other_objects ORDER BY schema_name, object_name LIMIT 5) AS sample
UNION ALL SELECT 'can_create_roles=' || (rolcreaterole OR rolsuper)::text FROM pg_roles WHERE rolname = current_user
UNION ALL SELECT 'mydba_roles_present=' || coalesce(string_agg(rolname, ',' ORDER BY rolname), '')
    FROM pg_roles WHERE rolname IN ($PREFLIGHT_MYDBA_ROLES);
SQL
}

preflight_sslmode_for_check() {
    case "${STATS_DB_SSLMODE:-prefer}" in
        verify-ca|verify-full) echo require ;;
        *) echo "${STATS_DB_SSLMODE:-prefer}" ;;
    esac
}

# Runs the query as MyDBA will reach the database; stdout = the key=value lines.
preflight_run_database_query() {
    local install_method="$1" check_namespace
    local -a network_arguments=()
    export PGHOST="$STATS_DB_HOST" PGPORT="${STATS_DB_PORT:-5432}" PGDATABASE="$STATS_DB_NAME"
    export PGUSER="$STATS_DB_USER" PGPASSWORD="$STATS_DB_PASSWORD" PGCONNECT_TIMEOUT=10
    export PGSSLMODE; PGSSLMODE="$(preflight_sslmode_for_check)"
    case "$install_method" in
        docker-compose)
            [ -n "${STATS_DB_NETWORK:-}" ] && network_arguments=(--network "$STATS_DB_NETWORK")
            preflight_database_query | docker run --rm -i ${network_arguments[@]+"${network_arguments[@]}"} \
                -e PGHOST -e PGPORT -e PGDATABASE -e PGUSER -e PGPASSWORD -e PGSSLMODE -e PGCONNECT_TIMEOUT \
                --entrypoint psql "$PREFLIGHT_IMAGE_REFERENCE" -X -A -t -q -v ON_ERROR_STOP=1 -f - ;;
        kubernetes)
            check_namespace="$MYDBA_NAMESPACE"
            # The first line of standard input is the password; the rest is the query.
            { printf '%s\n' "$STATS_DB_PASSWORD"; preflight_database_query; } \
                | kubectl -n "$check_namespace" run "mydba-preflight-$$" --rm -i --quiet --restart=Never \
                    --image="$PREFLIGHT_IMAGE_REFERENCE" --image-pull-policy=IfNotPresent \
                    --env="PGHOST=$PGHOST" --env="PGPORT=$PGPORT" --env="PGDATABASE=$PGDATABASE" \
                    --env="PGUSER=$PGUSER" --env="PGSSLMODE=$PGSSLMODE" --env="PGCONNECT_TIMEOUT=10" \
                    --command -- sh -c 'IFS= read -r PGPASSWORD; export PGPASSWORD; exec psql -X -A -t -q -v ON_ERROR_STOP=1 -f -' ;;
        ecs)
            if command -v psql > /dev/null 2>&1; then
                preflight_database_query | psql -X -A -t -q -v ON_ERROR_STOP=1 -f -
            elif command -v docker > /dev/null 2>&1; then
                preflight_database_query | docker run --rm -i \
                    -e PGHOST -e PGPORT -e PGDATABASE -e PGUSER -e PGPASSWORD -e PGSSLMODE -e PGCONNECT_TIMEOUT \
                    --entrypoint psql "$PREFLIGHT_IMAGE_REFERENCE" -X -A -t -q -v ON_ERROR_STOP=1 -f -
            else
                echo "neither psql nor Docker is installed on this machine" >&2
                return 1
            fi ;;
    esac
}

preflight_value() { sed -n "s/^$1=//p" "$2" | head -n 1; }

preflight_check_database() {
    local install_method="$1" query_output query_errors
    query_output="$(mktemp)"; query_errors="$(mktemp)"
    if ! preflight_run_database_query "$install_method" > "$query_output" 2> "$query_errors" \
        || ! grep -q '^server_version_num=' "$query_output"; then
        local first_error; first_error="$(grep -v '^[[:space:]]*$' "$query_errors" | head -n 1)"
        case "$install_method" in
            ecs) preflight_fail stats-database-reachable "cannot connect from this machine (${first_error:-no answer}). The task must reach it from its subnets; run this script from a machine in that VPC, or check host, port, name, role and password" ;;
            *) preflight_fail stats-database-reachable "cannot connect (${first_error:-no answer}); check STATS_DB_HOST (as MyDBA will see it), STATS_DB_PORT, the database name, the role and its password" ;;
        esac
        rm -f "$query_output" "$query_errors"
        return
    fi
    rm -f "$query_errors"
    preflight_ok stats-database-reachable "connected as $STATS_DB_USER"

    local server_version_num major_version
    server_version_num="$(preflight_value server_version_num "$query_output")"
    major_version=$((server_version_num / 10000))
    if [ "$major_version" -ge 14 ] && [ "$major_version" -le 18 ]; then
        preflight_ok stats-database-version "PostgreSQL $major_version"
    else
        preflight_fail stats-database-version "PostgreSQL $major_version is not supported; MyDBA's stats database must be PostgreSQL 14, 15, 16, 17 or 18"
    fi

    local is_mydba_database other_object_count other_objects_sample
    is_mydba_database="$(preflight_value is_mydba_database "$query_output")"
    other_object_count="$(preflight_value other_object_count "$query_output")"
    other_objects_sample="$(preflight_value other_objects_sample "$query_output")"
    if [ "$is_mydba_database" = "true" ]; then
        preflight_ok stats-database-empty "already a MyDBA database: MyDBA will use it as it is"
    elif [ "${other_object_count:-1}" = "0" ]; then
        preflight_ok stats-database-empty "no tables, views, sequences, functions or types outside extensions"
    else
        preflight_stop_required=1
        echo "FAIL stats-database-empty: it holds $other_object_count object(s) that are not MyDBA's, for example $other_objects_sample"
        echo "$PREFLIGHT_STOP_LINE"
    fi

    if [ "$(preflight_value can_create_roles "$query_output")" = "true" ]; then
        preflight_ok stats-role-can-create-roles "$STATS_DB_USER has CREATEROLE"
    else
        preflight_fail stats-role-can-create-roles "$STATS_DB_USER cannot create roles; ask the human to run, as a superuser or the provider's administrator user: ALTER ROLE $STATS_DB_USER CREATEROLE;"
    fi

    local mydba_roles_present
    mydba_roles_present="$(preflight_value mydba_roles_present "$query_output")"
    if [ "$is_mydba_database" = "true" ]; then
        preflight_ok server-roles "this database is the MyDBA installation that owns MyDBA's roles on this server"
    elif [ -z "$mydba_roles_present" ]; then
        preflight_ok server-roles "none of MyDBA's role names exist on this server"
    else
        preflight_stop_required=1
        echo "FAIL server-roles: the roles $mydba_roles_present already exist on this PostgreSQL server (another MyDBA installation, PostgREST, Supabase or other software). MyDBA's first start would grant to them and set their passwords, breaking whatever uses them"
        echo "$PREFLIGHT_ROLES_STOP_LINE"
    fi
    rm -f "$query_output"
}

# --- main ---------------------------------------------------------------------

preflight_main() {
    [ "$#" -eq 1 ] || preflight_usage
    local install_method="$1"
    case "$install_method" in docker-compose|kubernetes|ecs) ;; *) preflight_usage ;; esac

    preflight_check_container_runtime "$install_method"
    preflight_check_jq
    case "$install_method" in
        docker-compose|kubernetes) preflight_check_port ;;
    esac
    case "$install_method" in
        ecs) preflight_check_aws_identity ;;
    esac
    local database_check_possible=1
    preflight_check_settings "$install_method" || database_check_possible=0
    if [ "$install_method" = kubernetes ] && [ -n "${MYDBA_NAMESPACE:-}" ]; then
        if preflight_check_kubernetes_namespace; then
            preflight_check_kubernetes_permissions
        else
            database_check_possible=0
        fi
    fi
    if [ "$database_check_possible" -eq 1 ]; then
        preflight_check_database "$install_method"
    fi

    if [ "$preflight_stop_required" -eq 1 ]; then exit 2; fi
    if [ "$preflight_failure_count" -gt 0 ]; then exit 1; fi
    exit 0
}

preflight_main "$@"
