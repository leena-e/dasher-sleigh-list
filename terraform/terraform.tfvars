# No secrets in this file. It is committed to git.
team = "dasher"

# Console-built resources from goals 2-6 are kept; Terraform builds its own
# copies with this suffix (dasher-cluster-tf, dasher-get-gifts-tf, ...).
name_suffix = "-tf"

# Replace with your team's GitHub repository (not secrets, just names).
github_owner  = "leena-e"
github_repo   = "dasher-sleigh-list"
github_branch = "main"

desired_count = 3
