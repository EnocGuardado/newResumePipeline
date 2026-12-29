# enocguardado.com

[![pipeline](https://github.com/EnocGuardado/newResumePipeline/actions/workflows/pipeline.yml/badge.svg?branch=main)](https://github.com/EnocGuardado/newResumePipeline/actions/workflows/pipeline.yml)

My resume site, **[enocguardado.com](https://enocguardado.com)**, and the AWS infrastructure and CI/CD pipeline that run it. The page is plain HTML. The point of the repo is how it gets to production: Terraform for the AWS infrastructure, GitHub Actions for every deploy, and no stored AWS keys.

## How it works

```mermaid
flowchart LR
  PR[Pull request] --> Scans[Security scans]
  PR --> Plan[Terraform plan]
  Scans --> Gate{Gate}
  Plan --> Gate
  Gate -->|merge to main| Changed{Plan has changes?}
  Changed -->|yes| Approve[Manual approval]
  Approve --> Apply[Terraform apply]
  Apply --> Deploy[Upload and invalidate]
  Changed -->|no| Deploy
  Deploy --> S3[(Private S3 bucket)]
  Visitor((Visitor)) --> CF[CloudFront]
  CF --> S3
```

A single workflow, [`pipeline.yml`](.github/workflows/pipeline.yml), works out what changed and runs only the jobs that matter:

| Change | What runs |
| --- | --- |
| Page content | TruffleHog, then upload, cache invalidation and a smoke test |
| Terraform | The above, plus Checkov and a plan posted on the pull request. Applying it waits for approval. |
| Workflows | The page content jobs, plus zizmor |

[Pull request #1](https://github.com/EnocGuardado/newResumePipeline/pull/1) built the whole stack, with the Terraform plan in its comments.

## What's in AWS

- **S3** holds the site in a private bucket. Only this CloudFront distribution can read it, through origin access control.
- **CloudFront** serves it over HTTPS, redirects `www` to the apex with a CloudFront Function, and adds HSTS, a strict content security policy and other security headers.
- **ACM and Route 53** provide a DNS-validated certificate and the A and AAAA records.
- **IAM** trusts GitHub's OIDC provider, so each job gets short-lived credentials.

## Design decisions

**No stored AWS keys.** GitHub Actions logs in with OIDC. The trust policies match this repo's immutable IDs along with the branch, event or environment, so a renamed or recreated repo can't assume the roles.

**Three roles, split by risk.** One role would be simpler, but then unmerged pull request code could change infrastructure.

| Role | Used by | Can do |
| --- | --- | --- |
| `resume-plan` | Pull requests and `main` | Read the site stack and its state |
| `resume-apply` | The `infra` environment, after approval | Change the site stack, with no IAM permissions |
| `resume-deploy` | The `site` environment | Upload files and invalidate the cache |

**Two Terraform stacks.** `infra/bootstrap` creates the state bucket, OIDC provider and roles. I apply it by hand, so the pipeline can't change its own permissions. `infra/site` is everything else, and the pipeline manages it.

**One required check.** Jobs are skipped with `if` conditions instead of workflow path filters, because a workflow skipped by a path filter leaves its required check pending. A final `Gate` job sums up the results.

**The plan that was approved is the plan that runs.** On `main`, the plan is saved and the apply job uses that exact file. If nothing changed, there's no approval to click.

**Pinned dependencies.** Actions are pinned to commit SHAs and scanner images to digests, because tags can be moved. Dependabot proposes updates after a 7-day cooldown.

**S3 native state locking.** The state bucket is versioned and uses Terraform's lockfile, so there's no DynamoDB table to run.

## Trade-offs

- Checkov skips are listed in [`.checkov.yaml`](.checkov.yaml), each with a reason. For example, there's no WAF, because this is a static site with no backend.
- The apply role can manage any CloudFront distribution in the account, because the distribution's ID doesn't exist until Terraform creates it.
- If an apply is rejected or fails, the next content-only merge doesn't retry it. It needs a re-run or a manual run.

## Repo layout

```
site/                 The page, its assets and the PDF resume
infra/bootstrap/      State bucket, GitHub OIDC provider, IAM roles
infra/site/           S3, CloudFront, certificate, DNS
.github/workflows/    The pipeline
```
