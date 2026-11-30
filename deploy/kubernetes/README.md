# MyDBA on Kubernetes

- `manifests/`: plain manifests, applied with `kubectl apply -k`. Settings in `config.env`; the Secret is created from your shell (`secret.example.yaml` shows its shape and is never applied).
- `helm/mydba/`: the Helm chart; `values.yaml` lists every value.
- Both run exactly one MyDBA container per stats database: one replica, `Recreate` strategy.
- Follow [Install on Kubernetes](../../docs/install-kubernetes.md); every setting is in [Configuration](../../docs/configuration.md).
