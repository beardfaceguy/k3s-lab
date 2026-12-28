# Radicle seed node on k3s

An always-on [Radicle](https://radicle.dev) seed node at `seed.wint3rmute.com:8776`, running on the home k3s cluster.
It's also the cluster's first raw-TCP service, so it shows the parts an HTTP app never needs: a LoadBalancer Service, a StatefulSet with its own disk, and a router port forward.

Run every command from the top of the repo.

## Layout

| Path | What it is |
| --- | --- |
| `radicle/Dockerfile` | Multi-arch (amd64 + arm64) image from Radicle's prebuilt binaries: `rad`, `radicle-node`, `git-remote-rad`, `radicle-httpd` |
| `radicle/manifests/00-namespace.yaml` | The `radicle` namespace |
| `radicle/manifests/01-configmap.yaml` | The node's `config.json` (alias, listen address, external address, seeding policy) |
| `radicle/manifests/02-statefulset.yaml` | The node: 1 replica, a 10Gi volume as the Radicle home, an init container that makes the identity once |
| `radicle/manifests/03-services.yaml` | Headless Service for the StatefulSet, and a LoadBalancer Service for TCP 8776 |
| `radicle/manifests/04-statefulset-with-httpd.yaml` | Optional: the same StatefulSet with `radicle-httpd` added as a second container |
| `radicle/manifests/05-httpd-ingress.yaml` | Optional: Service and Traefik Ingress for `radicle-httpd` |

Versions: Radicle 1.11.0 and radicle-httpd 0.32.0 (the newest on radicle.dev/download, Dec 23 and Dec 24, 2026).

## 1. Build and push the image (once per Radicle release)

Radicle publishes no container image, and the community images out there are for older Radicle. This one downloads Radicle's own release tarballs and checks them: the node tarball against the checksums in Radicle's release post (pinned in the Dockerfile), and httpd against the `.sha256` file published beside it.

Pick a registry and change the `image:` lines in `02` and `04` if it isn't `ghcr.io/beardfaceguy/radicle-seed`.
Pis need a 64-bit OS: Radicle ships aarch64 builds only, no 32-bit ARM.

```bash
# one-time: a builder that can make arm64 images on an x86 box
docker buildx create --name multi --use
docker run --privileged --rm tonistiigi/binfmt --install arm64   # only if `docker buildx ls` doesn't list linux/arm64

# log in (for ghcr.io: a GitHub token with write:packages), then build both arches and push
echo "$GITHUB_TOKEN" | docker login ghcr.io -u beardfaceguy --password-stdin
docker buildx build --platform linux/amd64,linux/arm64 \
  -t ghcr.io/beardfaceguy/radicle-seed:1.11.0 --push radicle/
```

New ghcr.io packages start private. Either make the package public on GitHub, or give the cluster a pull secret and add `imagePullSecrets: [{name: ghcr}]` under the pod `spec:` in `02`/`04`:

```bash
kubectl -n radicle create secret docker-registry ghcr \
  --docker-server=ghcr.io --docker-username=beardfaceguy --docker-password="$GITHUB_TOKEN"
```

## 2. Deploy

```bash
kubectl apply -f radicle/manifests/00-namespace.yaml
# optional passphrase: create it now, before the first start (seeds usually skip it)
# kubectl -n radicle create secret generic radicle-passphrase --from-literal=RAD_PASSPHRASE='...'
kubectl apply -f radicle/manifests/01-configmap.yaml
kubectl apply -f radicle/manifests/02-statefulset.yaml
kubectl apply -f radicle/manifests/03-services.yaml

kubectl -n radicle get pods -o wide -w          # radicle-0 goes Init:0/1, then Running 1/1; note its NODE
kubectl -n radicle logs radicle-0 -c init       # first start prints "No Radicle identity ... creating one" and rad self
kubectl -n radicle get svc radicle-p2p          # EXTERNAL-IP lists the node IPs that answer on 8776
```

What happens on the first start: the init container sees no key in the volume, runs `rad auth --alias seed.wint3rmute.com --stdin` with the passphrase from the Secret (empty if there's no Secret), then copies `config.json` in. On every later start it finds the key and only copies the config. The node's identity lives only on that volume, so back up `keys/` if you'd mind getting a new Node ID:

```bash
kubectl -n radicle exec radicle-0 -c node -- tar -C /radicle -cf - keys > radicle-keys.tar   # keep it out of Git
```

### Pinned to one machine

k3s's default `local-path` storage makes the volume a plain folder on whichever machine the pod first lands on, and the pod stays on that machine from then on. If you care which machine that is (a Pi that's always on, say), uncomment the `nodeSelector` in `02` before the first apply. If that machine dies, so do the key and repos; Longhorn or an NFS StorageClass would fix that later.

## 3. Reach it from outside

1. **DNS:** `seed.wint3rmute.com` needs to point at your home IP, for example a CNAME to the name your dynamic DNS keeps current.
2. **Router:** forward TCP 8776 to the LAN IP of one machine listed under `EXTERNAL-IP` above. Every node answers, so pick one that stays on.
3. The node announces `seed.wint3rmute.com:8776` (`externalAddresses` in `01`), so peers know where to dial.

### Why a LoadBalancer Service and not Traefik

Port 8776 speaks Radicle's own protocol over raw TCP, so a normal Ingress (HTTP only) can't carry it. Two ways work on k3s:

- **LoadBalancer Service (used here):** k3s's ServiceLB runs a tiny `svclb-radicle-p2p` pod on each node that opens 8776 on the node's own IP and forwards into the Service. One file, nothing else to set up. It needs ServiceLB enabled (the k3s default) and port 8776 free on the nodes. To limit which nodes open the port, label them `svccontroller.k3s.cattle.io/enablelb=true`.
- **Traefik `IngressRouteTCP`:** Traefik needs a new entry point on 8776 first, set through a `HelmChartConfig` in `kube-system` (a `ports.radicle` entry with `port: 8776`, `expose.default: true`, `exposedPort: 8776`), then an `IngressRouteTCP` with `HostSNI(*)` pointing at a ClusterIP Service. That's worth it once you have several TCP services and want one front door with shared config, but it's three more moving parts for one port.

## 4. Check the node

```bash
kubectl -n radicle exec radicle-0 -c node -- rad self              # alias, DID / Node ID, home path
kubectl -n radicle exec radicle-0 -c node -- rad node status       # running, listen address, peers
kubectl -n radicle exec radicle-0 -c node -- rad node config --addresses   # what it announces
kubectl -n radicle logs radicle-0 -c node -f
```

From a machine outside your network, `rad node connect <NID>@seed.wint3rmute.com:8776` should succeed (the NID is the part after `did:key:` in `rad self`).

### What it seeds

The seeding policy is `block` (selective): the node only keeps repos you allow, so a Pi's disk doesn't fill with the whole network. Allow one with:

```bash
kubectl -n radicle exec radicle-0 -c node -- rad seed rad:<RID>
kubectl -n radicle exec radicle-0 -c node -- rad seed             # list what's allowed
```

To seed everything instead, change `seedingPolicy` in `01` to `{"default": "allow", "scope": "all"}`, re-apply it and restart the pod (`kubectl -n radicle delete pod radicle-0`). Config changes always go through `01`, because the init container copies it over `config.json` on every start.

## 5. Optional: the web API (radicle-httpd)

`radicle-httpd` serves a read-only JSON API over the node's repos, which is what lets radicle.network's explorer browse your seed. It runs as a second container in the same pod, on the same volume.

```bash
kubectl apply -f radicle/manifests/04-statefulset-with-httpd.yaml   # replaces 02; the pod restarts with 2/2 containers
kubectl apply -f radicle/manifests/05-httpd-ingress.yaml
kubectl -n radicle exec radicle-0 -c httpd -- radicle-httpd --help   # confirm the --listen flag on this version
curl -H 'Host: seed.wint3rmute.com' http://<any-node-ip>/api/v1
```

The explorer needs HTTPS. Port 443 on your router goes to the Caddy box today (Vikunja), so the simplest path is a Caddy block that sends this host on to the cluster: `seed.wint3rmute.com { reverse_proxy <any-k3s-node-ip>:80 }`. To leave httpd out again, apply `02` and `kubectl delete -f radicle/manifests/05-httpd-ingress.yaml`.

## Passphrase and OpenBao

Radicle's seeder guide says seeds generally don't need a key passphrase. If you set one, it comes from the `radicle-passphrase` Secret as `RAD_PASSPHRASE` (the variable Radicle reads to unlock the key without ssh-agent). The Secret is marked optional, so without it the key is made and used with no passphrase. It must exist before the first start, since that's when the key is made. Later, OpenBao can write the same Secret (for example through the External Secrets Operator or the Vault Secrets Operator) and nothing in the StatefulSet changes.

## Upgrade

Bump `RADICLE_VERSION`, `RADICLE_HTTPD_VERSION` and the two `RADICLE_SHA256_*` values in the Dockerfile, build with the new tag, change the `image:` lines, and re-apply `02` (or `04`). The volume and identity carry over.

## Not tested yet

These files were checked with kubeconform (all 8 objects valid) and the init script with `sh -n`, but the image hasn't been built and nothing has run on a cluster. Things to watch on the first run:

- the image build itself, including the binaries' folder layout inside the tarballs (`ls -l /out/bin` in the build log shows it)
- `rad auth --alias ... --stdin` creating the key without a terminal
- `radicle-httpd --listen 0.0.0.0:8080` (the flag name is from community images; `--help` confirms it)
