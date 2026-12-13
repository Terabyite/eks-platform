# EKS platform with Terraform, Argo CD and SLOs

A small but production-shaped Kubernetes platform on AWS, built from scratch with Terraform. It's a lab I can bring up, test, and destroy the same day, so the bill stays small.

> **Status: in progress.** The network and the EKS cluster are written in Terraform. Argo CD, monitoring, the SLOs and a break-it test come next (see [Roadmap](#roadmap)). This README only describes what is built so far.

## The problem

Most DevOps job adverts I read ask for managed Kubernetes (EKS), infrastructure as code, GitOps and SLO-based alerting. I wanted to build all of that myself, end to end, rather than only read about it, and to keep it cheap enough to run on my own AWS account.

## What I built (so far)

| File | What it does |
|---|---|
| `version.tf` | Pins the AWS provider (`~> 5.0`) and sets the region (`eu-west-1`, Ireland). |
| `vpc.tf` | A VPC (`10.0.0.0/16`) across 2 availability zones, with a private and a public subnet in each and one shared NAT gateway. It uses the community `terraform-aws-modules/vpc` module. |
| `eks.tf` | An EKS cluster (`udeh-lab`, Kubernetes 1.37) with a managed node group of **spot** instances (`t3.medium` / `t3a.medium`, 1 to 3 nodes). It uses `terraform-aws-modules/eks`. |
| `output.tf` | Prints the cluster name and region, which `kubectl` needs to connect. |

```
                Internet
                    |
        +-----------+-----------+
        |  public subnets (x2)  |   load balancers, NAT gateway
        +-----------+-----------+
                    |  (one NAT gateway)
        +-----------+-----------+
        |  private subnets (x2) |   EKS worker nodes (spot)
        +-----------------------+
          EKS control plane (managed by AWS)
```

### Choices and why

- **Worker nodes in private subnets.** They have no public IPs, and they reach the internet only through the NAT gateway.
- **Subnet tags** (`kubernetes.io/role/elb` and `internal-elb`). These tell AWS which subnets to use when Kubernetes asks for a public or an internal load balancer.
- **One NAT gateway, not one per zone.** A NAT gateway is billed per hour, so a lab doesn't need two. The trade-off is that if that zone goes down, the private subnets lose internet access. In production I'd use one per zone.
- **Spot instances with two instance types.** Spot is much cheaper than on-demand. Allowing two similar types makes it less likely AWS has no spare capacity to give me.
- **`enable_cluster_creator_admin_permissions`.** This gives the IAM identity that runs Terraform admin access to the cluster, so `kubectl` works straight after creation.

## How to run it

You need an AWS account, plus the AWS CLI (configured with `aws configure`), Terraform and `kubectl`.

```bash
git clone https://github.com/Terabyite/eks-platform.git
cd eks-platform
terraform init        # downloads the provider and modules
terraform plan        # shows what will be created; nothing is built yet
terraform apply       # builds it (takes about 15 minutes)

aws eks update-kubeconfig --name udeh-lab --region eu-west-1
kubectl get nodes     # should list 2 nodes, Ready

terraform destroy     # ALWAYS run this the same day
```

> The EKS control plane and the NAT gateway are billed every hour they exist, even when nothing is running on them. Destroy the lab when you're done.

## What broke and how I fixed it

| What happened | Cause | Fix |
|---|---|---|
| `terraform plan` failed: `"10.0.1102.0/24" is not a valid CIDR block` | A typo in `public_subnets`: an extra `1`. Each part of an IP address must be from 0 to 255, so `1102` is invalid. | Changed it to `10.0.102.0/24`. Terraform caught this at plan time, before anything was created in AWS. |

<!-- Add a row every time something breaks: what you saw, why, and the fix. -->

## What it costs

<!-- Fill in from your AWS bill (Billing > Bills) after your first full day: hours it ran, and the total in dollars. -->
_To be filled in after the first full test run._

## Roadmap

- [x] VPC and EKS cluster in Terraform
- [ ] Argo CD installed with Terraform (Helm)
- [ ] A sample app (Tradequora, a FastAPI service) deployed by Argo CD from a separate GitOps repo
- [ ] Prometheus and Grafana (kube-prometheus-stack)
- [ ] Availability and latency SLOs with burn-rate alerts (Sloth)
- [ ] CloudWatch Container Insights
- [ ] Break-it test: break the app on purpose and record how fast the alert fired
- [ ] Architecture diagram

## What I'd do next

<!-- Write this at the end: e.g. remote state in S3, one NAT gateway per zone, Karpenter for autoscaling, CI that runs terraform plan on every pull request. -->