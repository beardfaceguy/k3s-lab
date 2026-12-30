# wint3rmute.com

A static site: three files in a ConfigMap, served by two nginx pods behind
Traefik. HTTPS and the security headers belong to the front door (nginx outside
the cluster), which passes requests on.

Run everything from the top of the repo.

| To | Do |
| --- | --- |
| Deploy, or publish an edit to `apps/web/site/` | `kubectl apply -k apps/web` |
| Watch the update | `kubectl -n web rollout status deploy/web` |
| Undo quickly | `kubectl -n web rollout undo deploy/web`, then fix the files too, or the next apply brings the change back |
| Test | `apps/web/test.sh NODE_ADDRESS...` |
| Look at it | `kubectl -n web port-forward svc/web 8081:80`, then open <http://localhost:8081> |

Why it is built this way:

- **No image to build.** The files fit in a ConfigMap (limit: 1 MiB). Kustomize
  puts a hash of their contents in its name, so an edit starts a rolling update.
- **No lost requests during updates.** `maxUnavailable: 0` keeps both pods until
  a new one is ready, and the 5-second `preStop` lets Traefik stop sending
  requests to a pod before it exits.
- **nginx is pinned by digest** in `kustomization.yaml`. To update it, change the
  tag and digest together:
  `docker buildx imagetools inspect nginx:VERSION-alpine`.
- **Old ConfigMaps pile up**, one per edit, because undo needs them. List them
  with `kubectl -n web get cm` and delete the ones no ReplicaSet uses.
