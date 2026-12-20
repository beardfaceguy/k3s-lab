# Break it on purpose (Session 3)

Run these from the k3s-lab folder with the namespace set to `lab` (`kubectl config set-context --current --namespace=lab`).

| Failure | Cause it | What you see | Fix |
| --- | --- | --- | --- |
| ImagePullBackOff | `kubectl set image deploy/hello hello=nginxdemos/hello:nope` | One new pod shows ErrImagePull, then ImagePullBackOff; old pods keep serving | `kubectl rollout undo deploy/hello` |
| CrashLoopBackOff | `kubectl run crash --image=busybox:1.36 -- sh -c 'echo boom; exit 1'` | Restarts climb; `kubectl logs crash --previous` shows boom | `kubectl delete pod crash` |
| Pending | `kubectl set resources deploy/hello --requests=cpu=64` | One new pod stays Pending; its describe Events say Insufficient cpu | `kubectl rollout undo deploy/hello` |
| OOMKilled | `kubectl apply -f break/oom-pod.yaml` | `kubectl describe pod oom` shows Last State OOMKilled, exit code 137 | `kubectl delete pod oom` |
| Service with no endpoints | `kubectl patch svc hello -p '{"spec":{"selector":{"app":"helo"}}}'` | The busybox loop from session 2 fails; the EndpointSlice is empty | `kubectl apply -f manifests/02-service.yaml` |

Do one row at a time: cause it, look with the debug order below, fix it, and check that `kubectl get pods` is back to normal before the next.
The OOM test image (polinux/stress) only runs on x86.

The readiness-probe drill is in session 2 of the main README.

## Debug order

1. `kubectl get pods` for the status word
2. `kubectl describe pod <name>` and read Events at the bottom
3. `kubectl logs <name>` (add `--previous` after a crash)
4. `kubectl exec -it <name> -- sh` to look from inside
5. `kubectl get events --sort-by=.lastTimestamp` for the cluster view
