# EKS platform with Terraform, Argo CD and SLOs

A small but production-shaped Kubernetes platform on AWS, built from scratch with Terraform. It's a lab I can bring up, test, and destroy the same day, so the bill stays small.

> **Status: in progress.** The cluster, GitOps with Argo CD, my own app, Prometheus/Grafana and Datadog all work (first full run on 20 Dec 2026). The SLO alerts and a break-it test come next (see [Roadmap](#roadmap)).

## The problem

Most DevOps job adverts I read ask for managed Kubernetes (EKS), infrastructure as code, GitOps and monitoring. I wanted to build all of that myself, end to end, and keep it cheap enough to run on my own AWS account.

## What I built

| Part | What it does |
|---|---|
| `version.tf` | Pins the AWS and Helm providers and sets the region (`eu-west-1`, Ireland). |
| `vpc.tf` | A VPC (`10.0.0.0/16`) across 2 availability zones: a private and a public subnet in each, and one shared NAT gateway. |
| `eks.tf` | An EKS cluster (`udeh-lab`, Kubernetes 1.37) with a managed node group of **spot** instances (`t3.medium` / `t3a.medium`). |
| `argocd.tf` | Installs Argo CD into the cluster with Helm, as part of `terraform apply`. |
| `output.tf` | Prints the cluster name and region, which `kubectl` needs. |
| `datadog/datadog-agent.yaml` | Tells the Datadog Operator to run the Datadog agent on every node. |
| [platform-apps](https://github.com/Terabyite/platform-apps) | A second repo that Argo CD watches: my app (rates-api) and the monitoring stack. |
| rates-api | A small FastAPI app I wrote: converts naira (sample rates), exposes `/metrics` for Prometheus and `/fail` for alert testing. Image: `mztawhale/rates-api:1.0` on Docker Hub, built for both Intel and ARM. |

```
 GitHub: platform-apps ──watched by──> Argo CD ──deploys──> rates-api, monitoring
                                          |
 Internet                                 |  (all inside the EKS cluster)
    |                                     |
 public subnets (x2)    NAT gateway, load balancers
    |
 private subnets (x2)   2 spot worker nodes
    |
 EKS control plane (managed by AWS)
```

The two worker nodes landed in the two private subnets, one per zone (`10.0.1.x` and `10.0.2.x`):

![kubectl shows 2 Ready nodes](docs/kubectl-nodes.png)

### GitOps with Argo CD

I don't run `kubectl apply` for my apps. I push YAML to the `platform-apps` repo, and Argo CD makes the cluster match it. Both apps are Healthy and Synced:

![Argo CD with monitoring and rates-api](docs/argocd-apps.png)

Each part runs in its own namespace (`argocd`, `monitoring`, `rates-api`):

![kubectl get pods -A](docs/kubectl-pods.png)

### Monitoring: Prometheus and Grafana

kube-prometheus-stack (Prometheus, Grafana, Alertmanager) is installed by Argo CD from the community Helm chart:

![Grafana cluster dashboard](docs/grafana-cluster.png)

### Monitoring: Datadog

The Datadog agent runs on both nodes, installed with the Datadog Operator. The API key lives in a Kubernetes secret, never in Git.

![Datadog sees both nodes of udeh-lab](docs/datadog-nodes.png)

A monitor alerts if the nodes' average CPU stays above 80% for 5 minutes:

![Datadog CPU monitor](docs/datadog-monitor.png)

### Choices and why

- **Worker nodes in private subnets.** No public IPs; they reach the internet only through the NAT gateway.
- **One NAT gateway, not one per zone.** It's billed per hour, so a lab doesn't need two. The trade-off: if that zone fails, the private subnets lose internet access. In production I'd use one per zone.
- **Spot instances with two instance types.** Much cheaper than on-demand, and two types make it less likely AWS has no spare capacity.
- **Two repos.** `eks-platform` builds the platform; `platform-apps` holds what runs on it. Changing an app never touches Terraform.

## How to run it

You need an AWS account, plus the AWS CLI, Terraform, `kubectl` and Helm.

```bash
git clone https://github.com/Terabyite/eks-platform.git
cd eks-platform
terraform init
terraform plan
terraform apply          # about 15 to 20 minutes

aws eks update-kubeconfig --name udeh-lab --region eu-west-1
kubectl get nodes        # 2 nodes, Ready

# Argo CD password, then open https://localhost:8080 (user admin)
kubectl -n argocd get secret argocd-initial-admin-secret \
  -o jsonpath="{.data.password}" | base64 -d; echo
kubectl -n argocd port-forward svc/argocd-server 8080:443

# In another terminal, from the platform-apps repo
kubectl apply -f argocd/monitoring-app.yaml
kubectl apply -f argocd/rates-api-app.yaml
```

Shutting down (always the same day):

```bash
kubectl delete datadogagent datadog
helm uninstall datadog-operator
kubectl -n argocd delete applications --all
terraform destroy
```

> The EKS control plane and the NAT gateway are billed every hour they exist. Destroy the lab when you're done.

## What broke and how I fixed it

| What happened | Cause | Fix |
|---|---|---|
| `terraform plan`: `"10.0.1102.0/24" is not a valid CIDR block` | Typo in `public_subnets`. Each part of an IP address must be 0 to 255. | Changed it to `10.0.102.0/24`. Caught at plan time, before anything was built. |
| Found in review before the first apply | `eks.tf` used `module.vpc.default_vpc_id` (AWS's default VPC) and `instance_type` (a key the module ignores). | Changed to `module.vpc.vpc_id` and `instance_types`. |
| `docker build`: `open Dockerfile: no such file` | The Dockerfile and `requirements.txt` hadn't been created yet. | Created both in the app folder. |
| Container started then: `/bin/sh: [: missing ]` | The `CMD` line wasn't valid JSON, so Docker ran it through the shell. | Rewrote it as `CMD ["uvicorn", "app:app", "--host", "0.0.0.0", "--port", "8000"]`. |
| `SyntaxError` and `ModuleNotFoundError` in `app.py` | A missing comma, and `fastpi` instead of `fastapi` in an import. | Fixed the typos and rebuilt the image (the image holds its own copy of the code). |
| `kubectl`: `connection to localhost:8080 refused` | kubectl had no cluster selected. | `aws eks update-kubeconfig` for EKS; `orb start k8s` for local tests. |
| `kubectl apply`: `no objects passed to apply` | `monitoring-app.yaml` was empty: never saved. | Wrote the file again and checked it with `cat` before applying. |
| Argo CD: monitoring app Healthy but OutOfSync | The first sync of a big chart hadn't finished. | Waited; it synced by itself. |
| `kubectl get pods` showed nothing | My app runs in the `rates-api` namespace, not `default`. | `kubectl get pods -n rates-api`, or `-A` for everything. |

## What it costs

<!-- Fill in from your AWS bill (Billing > Bills): hours it ran on 20 Dec, and the total in dollars. -->
_To be filled in from the AWS bill for 20 Dec._

## Roadmap

- [x] VPC and EKS cluster in Terraform
- [x] Argo CD installed with Terraform (Helm)
- [x] My own app (rates-api, FastAPI) deployed by Argo CD from a separate GitOps repo
- [x] Prometheus and Grafana (kube-prometheus-stack)
- [x] Datadog agent and a CPU monitor
- [ ] Availability and latency SLOs with burn-rate alerts (Sloth)
- [ ] CloudWatch Container Insights
- [ ] Break-it test: break the app on purpose and record how fast the alert fires
- [ ] Architecture diagram

## What I'd do next

<!-- Write this at the end: e.g. remote state in S3, one NAT gateway per zone, Karpenter for autoscaling, CI that runs terraform plan on every pull request. -->
