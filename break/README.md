# Break it on purpose (Session 3)

Run these with the namespace set to `lab` (`kubectl config set-context --current --namespace=lab`).
For each one, look first, then fix.

| Failure | Cause it | What you see | Fix |
| --- | --- | --- | --- |
| ImagePullBackOff | `kubectl set image deploy/hello hello=nginxdemos/hello:nope` | Events: failed to pull image | `kubectl rollout undo deploy/hello` |
| CrashLoopBackOff | `kubectl run crash --image=busybox:1.36 -- sh -c 'echo boom; exit 1'` | Restarts climbing; `kubectl logs crash --previous` shows boom | `kubectl delete pod crash` |
| Pending | `kubectl set resources deploy/hello --requests=cpu=64` | Events: Insufficient cpu | `kubectl set resources deploy/hello --requests=cpu=50m` |
| OOMKilled | `kubectl apply -f break/oom-pod.yaml` | Last state: OOMKilled, exit code 137 | `kubectl delete pod oom` |
| Service with no endpoints | `kubectl patch svc hello -p '{"spec":{"selector":{"app":"helo"}}}'` | curl hangs; EndpointSlice is empty | `kubectl patch svc hello -p '{"spec":{"selector":{"app":"hello"}}}'` |
| Readiness never passes | Set the readiness port to 8080 in `manifests/05-deployment-full.yaml` and apply | New pods never Ready; rollout stalls; old pods keep serving | Set it back to 80 and apply |

## Debug order

1. `kubectl get pods` for the status word
2. `kubectl describe pod <name>` and read Events at the bottom
3. `kubectl logs <name>` (add `--previous` after a crash)
4. `kubectl exec -it <name> -- sh` to look from inside
5. `kubectl get events --sort-by=.lastTimestamp` for the cluster view
