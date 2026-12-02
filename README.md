# OrderFlow: Order Processing Platform on AWS

A small order-processing service (Spring Boot + Postgres + SQS worker) running on a real AWS environment. Everything around the app is built the way a DevOps team would: infrastructure as code, a CI pipeline, secrets management, monitoring with a tested alert, and cost controls. The whole thing is designed for a $10-15/month budget.

**Status:** Phases 0-8 complete. Deploys are still manual (see "What is not built yet").

**Stack:** AWS (EC2, VPC, ECR, SQS, IAM, SSM, Budgets, EventBridge Scheduler), Terraform, Kubernetes (k3s), Docker, GitHub Actions (OIDC), Prometheus, Grafana, Spring Boot, PostgreSQL

## Architecture

![OrderFlow Architecture](docs/architecture-diagram.svg)

How it flows:

1. A developer pushes code to `main`.
2. GitHub Actions builds the Docker image and pushes it to Amazon ECR. It logs in to AWS with OIDC, so no AWS keys are stored in GitHub.
3. The k3s cluster on one EC2 server pulls the image and runs it.
4. The API saves orders in Postgres and sends each order to an SQS queue.
5. A background worker reads the queue and processes the order.
6. Prometheus and Grafana watch the app and the server.
7. A budget alert and a nightly auto-stop keep the AWS bill under control.

## What is built

- **Infrastructure as code:** Terraform with a reusable network module (VPC, public subnet, internet gateway, route table, security group), plus EC2, ECR, SQS access and IAM roles with least privilege.
- **Kubernetes:** k3s on a single EC2 server, with `staging` and `monitoring` namespaces. Postgres uses a persistent volume so data survives restarts.
- **Application:** Spring Boot 4 / Java 21 API with Postgres (JPA) and an SQS worker. Multi-stage Docker build.
- **CI:** GitHub Actions builds the image and pushes it to ECR. Images are tagged with the commit SHA and `latest`. ECR scans every image on push.
- **No stored cloud keys:** GitHub logs in with OIDC, and the trust policy only allows this repository.
- **Secrets:** Database passwords live in Kubernetes Secrets and AWS SSM Parameter Store. Nothing secret is in Git.
- **Image pulls:** ECR login tokens expire after 12 hours. A cron job renews them every 6 hours and again at boot.
- **Monitoring:** Prometheus, Grafana and node-exporter. The dashboard and alert rules are files in this repo, so they come back after every restart. Grafana is only reachable through an SSH tunnel.
- **Cost controls:** A $15 monthly AWS Budget with email alerts (50% and 80% actual, 100% forecast), and a scheduler that stops the server every night at 11 PM Sri Lanka time. Both are defined in Terraform.
- **Audit script:** `scripts/aws-audit.sh` lists what is running so nothing stays forgotten.

## Cost decisions (and why)

| Decision | Alternative considered | Why this choice |
|---|---|---|
| EC2 + k3s | EKS | The EKS control plane alone is about $73/month, far over a $10-15/month budget |
| Postgres in-cluster | RDS | RDS after free tier is about $12-13/month, which would use the whole budget |
| No NAT Gateway | NAT Gateway | About $32/month is not justified for a project with no real traffic |
| SQS | Self-hosted queue | A managed queue with a permanent free tier at this scale, nothing to run |
| Nightly auto-stop | Always on | Stops paying for compute when nobody is using the server |

## Monitoring

Prometheus scrapes the app and the server every 30 seconds. Grafana shows them on the OrderFlow dashboard.

![OrderFlow Grafana dashboard](docs/grafana-dashboard.png)

Three alert rules watch for the app being down, low server memory and a nearly full disk. The app-down rule was tested by switching the app off on purpose, and it fired:

![Alert firing](docs/alert-firing.png)

## Problems I hit and how I solved them

These are real problems from building this project.

| Problem | Cause | Fix |
|---|---|---|
| GitHub could not assume the AWS role (OIDC error) | The token's `sub` claim had a different format than I expected | Printed the real token claim and fixed the trust policy |
| ECR push returned 403 | The role was missing some ECR layer permissions | Added the missing actions, scoped to the one repository |
| `ImagePullBackOff` kept coming back | ECR login tokens expire after 12 hours | Cron renewal every 6 hours, plus renewal at boot |
| Server froze, then pods were evicted | t3.micro ran out of memory, then the 8GB disk filled up | Moved to t3.small and grew the disk to 20GB |
| Changed the Postgres password but the app still failed | The data volume kept the old password | Recreated the volume so Postgres initialized again |
| A 674MB provider and the state file were committed to Git | No `.gitignore` at the start | Added `.gitignore` and rewrote the commit |
| "Requests per second" panel looked wrong | It was counting Prometheus scraping the app | Excluded the `/actuator` paths from the panel |
| AWS bill went over the $15 budget | A forgotten old server was still running | Found it with Cost Explorer, stopped it, added the nightly auto-stop |

## What I learned

- Short-lived credentials (OIDC) are safer than stored keys, but anything that expires must be renewed automatically.
- Build images in CI, not on the server, and tag them with the commit SHA so you always know what is running.
- An alert you have never seen fire is only a hope, so test it.
- Cost is part of the design: budgets, auto-stop and audits across all resources and regions.
- Debug with real data (print the token, read the logs) instead of guessing.

## What is not built yet

Being honest about the gaps:

- **Deploys are manual.** CI builds and pushes the image, but I restart the pods myself. So this is a CI pipeline, not full CI/CD. Automatic deploy is the next step.
- **No production namespace or approval gate.**
- **Alerts show in Grafana only.** Email or Slack notifications are planned.
- **Terraform state is local.** Remote state (S3 + DynamoDB locking) is planned.
- **No network policies** between pods.

## Project layout

```
.github/workflows/   CI pipeline (build and push to ECR)
app/                 Spring Boot app, Dockerfile
k8s/staging/         Postgres and API manifests
k8s/monitoring/      Prometheus, Grafana, node-exporter
terraform/           AWS infrastructure and cost controls
scripts/             AWS audit and ECR token renewal scripts
docs/                Architecture diagram and screenshots
```

## Security notes

- No AWS keys, passwords or `.tfvars` files are in this repo (see `.gitignore`).
- The root AWS account is not used. Its access keys are deactivated.
- Each IAM role has only the permissions it needs.
- Prometheus and Grafana are not exposed to the internet.

## Progress log

- [x] Phase 0 - Repo structure and planning
- [x] Phase 1 - Terraform networking (VPC, subnet, security group)
- [x] Phase 2 - EC2 + k3s cluster (t3.micro resized to t3.small for memory)
- [x] Phase 3 - Application (Spring Boot + Postgres + SQS worker)
- [x] Phase 4 - CI: GitHub Actions builds and pushes the image to ECR with OIDC
- [x] Phase 5 - Secrets management (SSM Parameter Store + Kubernetes Secrets)
- [x] Phase 6 - Observability (Prometheus, Grafana, node-exporter, alert rules)
- [x] Phase 7 - Cost controls (budget alert, nightly auto-stop)
- [x] Phase 8 - Final polish (diagram, evidence, README)

## About

Built by Dakshina, a final-year IT student and DevOps intern in Sri Lanka, as a hands-on follow-up to an earlier intern project. Open to junior DevOps and cloud roles.

GitHub: [Dakshinab](https://github.com/Dakshinab)
