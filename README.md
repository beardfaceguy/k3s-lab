# k3s-lab

A weekend of hands-on Kubernetes on a home k3s cluster. k3s is certified Kubernetes, so these manifests work unchanged on EKS or any other cluster.

## Layout

| Path | What it is | Session |
| --- | --- | --- |
| `manifests/00-namespace.yaml` | The `lab` namespace | 1 |
| `manifests/01-deployment.yaml` | Starting Deployment, 2 replicas | 1 |
| `manifests/02-service.yaml` | ClusterIP Service | 2 |
| `manifests/03-ingress.yaml` | Ingress through bundled Traefik | 2 |
| `manifests/04-configmap.yaml` | Config injected as env vars | 2 |
| `manifests/05-deployment-full.yaml` | Deployment with config, secret and probes | 2 |
| `break/` | Failure drills and the debug order | 3 |

## Session 1: install

On the x86 server box (unique hostname, Ubuntu or Debian):

```bash
curl -sfL https://get.k3s.io | sh -s - --write-kubeconfig-mode 644
kubectl get nodes -o wide
kubectl get pods -A
```

Then:

```bash
git clone https://github.com/beardfaceguy/k3s-lab && cd k3s-lab
kubectl apply -f manifests/00-namespace.yaml
kubectl config set-context --current --namespace=lab
kubectl apply -f manifests/01-deployment.yaml
kubectl get deploy,rs,pods -l app=hello
```

## Session 2: traffic, config, probes

```bash
kubectl apply -f manifests/02-service.yaml
kubectl run tmp --rm -it --image=busybox:1.36 --restart=Never -- \
  sh -c 'for i in 1 2 3 4; do wget -qO- http://hello.lab.svc.cluster.local | grep name; done'

kubectl apply -f manifests/03-ingress.yaml
curl -H 'Host: hello.lab.local' http://<box-ip>/

kubectl apply -f manifests/04-configmap.yaml
kubectl create secret generic hello-secret --from-literal=DB_PASSWORD=not-a-real-password
kubectl apply -f manifests/05-deployment-full.yaml
kubectl exec deploy/hello -- env | grep -E 'GREETING|LOG_LEVEL|DB_'
```

The secret is created by command and kept out of Git on purpose.

## Session 3: scale, roll out, roll back

```bash
kubectl scale deploy/hello --replicas=5
kubectl set image deploy/hello hello=nginxdemos/hello:latest
kubectl rollout status deploy/hello
kubectl rollout history deploy/hello
kubectl rollout undo deploy/hello
```

Then work through `break/README.md`.

## Optional: add a Raspberry Pi agent

```bash
# on the server
sudo cat /var/lib/rancher/k3s/server/node-token
# on the Pi (64-bit OS)
curl -sfL https://get.k3s.io | K3S_URL=https://<server-ip>:6443 K3S_TOKEN=<token> sh -
```

If `k3s-agent` keeps restarting, run `sudo k3s check-config`. Missing memory cgroups are fixed by adding `cgroup_memory=1 cgroup_enable=memory` to the end of the line in `/boot/firmware/cmdline.txt` and rebooting.

## Start over

`/usr/local/bin/k3s-uninstall.sh` on the server, `/usr/local/bin/k3s-agent-uninstall.sh` on agents.
