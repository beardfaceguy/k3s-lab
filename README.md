# k3s-lab

A weekend of hands-on Kubernetes on a home k3s cluster. k3s is certified Kubernetes, so these manifests work unchanged on EKS or any other cluster.

Run every command from this folder (the top of the repo), with `lab` set as your namespace.

## Layout

| Path | What it is | Session |
| --- | --- | --- |
| `manifests/00-namespace.yaml` | The `lab` namespace | 1 |
| `manifests/01-deployment.yaml` | Starting Deployment, 2 replicas of nginxdemos/hello | 1 |
| `manifests/02-service.yaml` | ClusterIP Service | 2 |
| `manifests/03-ingress.yaml` | Ingress through the Traefik bundled with k3s | 2 |
| `manifests/04-configmap.yaml` | Config injected as environment variables | 2 |
| `manifests/05-deployment-full.yaml` | The same Deployment with config, a secret and probes | 2 |
| `break/` | Failure drills and the debug order | 3 |
| `apps/web/` | A real service: the wint3rmute.com site (Kustomize, ConfigMap, rolling updates without lost requests). See `apps/web/README.md` | after 3 |
| `radicle/` | A real service: a Radicle seed node (own image, StatefulSet, raw-TCP LoadBalancer). See `radicle/README.md` | after 3 |

## Session 1: install and first Deployment

On the x86 server machine (unique hostname, any modern Linux):

```bash
curl -sfL https://get.k3s.io | sh -s - --write-kubeconfig-mode 644
kubectl get nodes -o wide
kubectl get pods -A
```

Make your own kubeconfig so `kubectl config` works without sudo:

```bash
mkdir -p ~/.kube && sudo cp /etc/rancher/k3s/k3s.yaml ~/.kube/config && sudo chown $USER ~/.kube/config
export KUBECONFIG=~/.kube/config         # in fish: set -Ux KUBECONFIG ~/.kube/config
```

Then:

```bash
git clone https://github.com/beardfaceguy/k3s-lab && cd k3s-lab
kubectl apply -f manifests/00-namespace.yaml
kubectl config set-context --current --namespace=lab
kubectl apply -f manifests/01-deployment.yaml
kubectl get deploy,rs,pods -l app=hello
kubectl get pods -w                       # terminal 1; Ctrl+C to stop
kubectl delete pod <one-hello-pod-name>   # terminal 2: watch it get replaced
```

## Session 2: traffic, config, probes

**First, make `lab` your current namespace.** The manifests name `lab` themselves, so `kubectl apply` always puts things there, but a plain `kubectl get` looks only in your current namespace, and k3s can reset that to `default` when it restarts. Run this at the start of every session:

```bash
kubectl config set-context --current --namespace=lab
kubectl config view --minify | grep namespace   # should print: namespace: lab
```

Then:

```bash
git pull
kubectl apply -f manifests/01-deployment.yaml
kubectl apply -f manifests/02-service.yaml
kubectl get endpointslices -l kubernetes.io/service-name=hello

# call the Service by name; you should see both pod names (run again if not)
kubectl run tmp --rm -it --image=busybox:1.36 --restart=Never -- \
  sh -c 'for i in 1 2 3 4 5 6; do wget -qO- http://hello.lab.svc.cluster.local | grep -i name; done'

# NodePort, then back to a plain ClusterIP
kubectl patch svc hello -p '{"spec":{"type":"NodePort"}}'
kubectl get svc hello                     # note the 3xxxx port
curl http://<server-ip>:<3xxxx-port>/
kubectl delete svc hello && kubectl apply -f manifests/02-service.yaml

# Ingress through Traefik
kubectl apply -f manifests/03-ingress.yaml
curl -H 'Host: hello.lab.local' http://<server-ip>/

# config, a secret (kept out of Git on purpose), then the full Deployment
kubectl apply -f manifests/04-configmap.yaml
kubectl create secret generic hello-secret --from-literal=DB_PASSWORD=not-a-real-password
kubectl apply -f manifests/05-deployment-full.yaml
kubectl rollout status deploy/hello
kubectl exec deploy/hello -- env | grep -E 'GREETING|LOG_LEVEL|DB_'
kubectl get secret hello-secret -o jsonpath='{.data.DB_PASSWORD}' | base64 -d; echo
```

Readiness-probe drill: break the probe, watch the rollout stall while the old pods keep serving, then restore the file.

```bash
sed -i 's/port: 80   # change/port: 8080   # change/' manifests/05-deployment-full.yaml
kubectl apply -f manifests/05-deployment-full.yaml
kubectl get pods -w                       # one new pod stays 0/1; Ctrl+C to stop
git checkout manifests/05-deployment-full.yaml
kubectl apply -f manifests/05-deployment-full.yaml
```

## Session 3: scale, roll out, roll back, break it

```bash
kubectl scale deploy/hello --replicas=5
kubectl set image deploy/hello hello=nginxdemos/hello:latest
kubectl annotate deploy/hello kubernetes.io/change-cause="switch to the latest tag"
kubectl rollout status deploy/hello
kubectl get rs
kubectl rollout history deploy/hello
kubectl rollout undo deploy/hello

# optional autoscaling; delete it afterwards, or it overrides kubectl scale
kubectl autoscale deploy hello --cpu-percent=50 --min=2 --max=6
kubectl get hpa -w
kubectl delete hpa hello
```

Then work through `break/README.md`.

## Optional: add a second machine as an agent

```bash
# on the server
sudo cat /var/lib/rancher/k3s/server/node-token
# on the second machine (x86 Linux, or a Pi with a 64-bit OS); this joins the server's cluster
curl -sfL https://get.k3s.io | K3S_URL=https://<server-ip>:6443 K3S_TOKEN=<token> sh -
```

If the node never shows Ready, check the server's firewall: TCP 6443 from agents, and UDP 8472 and TCP 10250 between nodes.
On a Pi, if `k3s-agent` keeps restarting, run `sudo k3s check-config`. Missing memory cgroups are fixed by adding `cgroup_memory=1 cgroup_enable=memory` to the end of the line in `/boot/firmware/cmdline.txt` and rebooting.

```bash
kubectl get nodes -L kubernetes.io/arch
kubectl scale deploy/hello --replicas=6 && kubectl get pods -o wide
kubectl drain <new-node> --ignore-daemonsets --delete-emptydir-data
kubectl uncordon <new-node>
```

## After the lab: a Radicle seed node

`radicle/` runs a Radicle seed node at `seed.wint3rmute.com:8776`: a home-built multi-arch image, a StatefulSet with its own volume, and a LoadBalancer Service for raw TCP. Build, deploy and check steps are in `radicle/README.md`.

## Start over

`/usr/local/bin/k3s-uninstall.sh` on the server, `/usr/local/bin/k3s-agent-uninstall.sh` on agents.
