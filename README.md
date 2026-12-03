# EJAM archive web app: deploy branch

This branch holds only the files that build and deploy the **archive** EJAM
Shiny web app (EJAM v3.2022.3, ACS 2018-2022) to AWS ECS Fargate, at
<https://ejam-archive.publicenvirodata.org>. It does not hold the EJAM package
source. The `Dockerfile` installs EJAM from GitHub at the tag in
`ARG EJAM_VERSION` (`v3.2022.3-archive`; never move that tag), and downloads the
`ejamdata` release named in `ARG EJAMDATA_VERSION` (`v3.2022.3`).

| File | Purpose |
|---|---|
| `Dockerfile` | Builds the archive app image; pins `EJAM_VERSION` and `EJAMDATA_VERSION` |
| `launch_archive.R` | Start-up script that the build copies into the image. It starts the app (`isPublic = TRUE`) and adds the notice that links to the article on known problems in v3.2022.3 |
| `ejam-infra/main.tf` | Terraform for the AWS infrastructure |
| `ejam-infra/archive.tfvars` | The archive service's settings: its size, its address, and the image it runs (`container_image`) |
| `ejam-infra/prod.tfvars`, `ejam-infra/dev.tfvars` | Copies kept from the branch this one was made from. Do not apply them from here: production and dev are managed from `prod-deploy` and `dev-deploy` |

**Nothing deploys automatically from this branch.** It has no GitHub Actions
workflows, on purpose. The archive is not expected to change, and the prod and
dev deploy workflows were removed from this branch so that an archive image
cannot be sent to production or dev by mistake. Merging or pushing here changes
nothing that is running.

The archive is built and deployed by hand, with its own image repository
(`ejam-archive`) and its own Terraform state key (`archive/terraform.tfstate`,
never the `prod/` or `dev/` key). The procedure is in the article
[Deploying the Web App to AWS](https://public-environmental-data-partners.github.io/EJAM/dev/articles/dev-deployment.html),
in the section "Two data vintages: the current and archive apps". Its source is
`vignettes/dev-deployment.Rmd` on the `development` branch.

That section is added by
[pull request #687](https://github.com/Public-Environmental-Data-Partners/EJAM/pull/687).
If the published article does not show it yet, the pull request is not merged
and published yet. Until it is, use the record of the first deploy, which has
the commands that were used:
[a comment on issue #686](https://github.com/Public-Environmental-Data-Partners/EJAM/issues/686#issuecomment-7385650646).
