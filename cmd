
$Owner = "coronationcareer-spec"
$Repo = "company-portal-docs"
$DefaultBranch = "main"

$Base = "$HOME\GitHub-Evidence"
$Evidence = "$Base\$Repo-evidence"
$Repository = "$Evidence\repository"
$Activity = "$Evidence\issue-activity"
$PRActivity = "$Evidence\pull-request-activity"
$Zip = "$Base\$Repo-evidence.zip"
$Bundle = "$Evidence\repository-history.bundle"

# Check GitHub authentication
gh auth status
if ($LASTEXITCODE -ne 0) { throw "GitHub authentication failed." }

# Create folders
New-Item -ItemType Directory -Force -Path $Evidence, $Activity, $PRActivity | Out-Null

# Clone repository if necessary
if (-not (Test-Path "$Repository\.git")) {
    if (Test-Path $Repository) {
        Remove-Item $Repository -Recurse -Force
    }

    gh repo clone "$Owner/$Repo" "$Repository"
    if ($LASTEXITCODE -ne 0) { throw "Repository clone failed." }
}
else {
    Write-Host "Existing repository found. Updating..." -ForegroundColor Yellow

    Set-Location $Repository

    # Do not overwrite uncommitted local changes
    $GitChanges = git status --porcelain
    if ($GitChanges) {
        throw "Local changes detected. Commit or safely back them up before running this export."
    }

    # Fetch all branches and latest remote changes
    git fetch origin --prune
    if ($LASTEXITCODE -ne 0) { throw "Git fetch failed." }

    # Update main branch
    git switch $DefaultBranch
    if ($LASTEXITCODE -ne 0) { throw "Could not switch to $DefaultBranch." }

    git pull --ff-only origin $DefaultBranch
    if ($LASTEXITCODE -ne 0) { throw "Main branch update failed." }

    Write-Host "Repository successfully updated." -ForegroundColor Green
}

# Export repository details
gh repo view "$Owner/$Repo" --json name,description,url,visibility,createdAt,updatedAt |
    Out-File "$Evidence\repository-details.json" -Encoding utf8
if ($LASTEXITCODE -ne 0) { throw "Repository details export failed." }

# Export all issues
gh api "repos/$Owner/$Repo/issues?state=all&per_page=100" |
    Out-File "$Evidence\issues.json" -Encoding utf8
if ($LASTEXITCODE -ne 0) { throw "Issues export failed." }

# Export labels
gh api "repos/$Owner/$Repo/labels?per_page=100" |
    Out-File "$Evidence\labels.json" -Encoding utf8
if ($LASTEXITCODE -ne 0) { throw "Labels export failed." }

# Export milestones
gh api "repos/$Owner/$Repo/milestones?state=all&per_page=100" |
    Out-File "$Evidence\milestones.json" -Encoding utf8
if ($LASTEXITCODE -ne 0) { throw "Milestones export failed." }

# Export issue comments and events
$Issues = Get-Content "$Evidence\issues.json" -Raw | ConvertFrom-Json

foreach ($Issue in $Issues) {
    if ($Issue.pull_request) { continue }

    $N = $Issue.number
    Write-Host "Exporting issue #$N"

    gh api "repos/$Owner/$Repo/issues/$N/comments?per_page=100" |
        Out-File "$Activity\issue-$N-comments.json" -Encoding utf8
    if ($LASTEXITCODE -ne 0) { throw "Issue comments export failed: #$N" }

    gh api "repos/$Owner/$Repo/issues/$N/events?per_page=100" |
        Out-File "$Activity\issue-$N-events.json" -Encoding utf8
    if ($LASTEXITCODE -ne 0) { throw "Issue events export failed: #$N" }
}

# Export pull requests
gh api "repos/$Owner/$Repo/pulls?state=all&per_page=100" |
    Out-File "$Evidence\pull-requests.json" -Encoding utf8
if ($LASTEXITCODE -ne 0) { throw "Pull request export failed." }

$PullRequests = Get-Content "$Evidence\pull-requests.json" -Raw | ConvertFrom-Json

foreach ($PR in $PullRequests) {
    $N = $PR.number
    Write-Host "Exporting pull request #$N"

    gh api "repos/$Owner/$Repo/pulls/$N/reviews?per_page=100" |
        Out-File "$PRActivity\pr-$N-reviews.json" -Encoding utf8
    if ($LASTEXITCODE -ne 0) { throw "PR reviews export failed: #$N" }

    gh api "repos/$Owner/$Repo/pulls/$N/comments?per_page=100" |
        Out-File "$PRActivity\pr-$N-comments.json" -Encoding utf8
    if ($LASTEXITCODE -ne 0) { throw "PR comments export failed: #$N" }

    gh api "repos/$Owner/$Repo/issues/$N/comments?per_page=100" |
        Out-File "$PRActivity\pr-$N-conversation.json" -Encoding utf8
    if ($LASTEXITCODE -ne 0) { throw "PR conversation export failed: #$N" }

    gh api "repos/$Owner/$Repo/pulls/$N/commits?per_page=100" |
        Out-File "$PRActivity\pr-$N-commits.json" -Encoding utf8
    if ($LASTEXITCODE -ne 0) { throw "PR commits export failed: #$N" }
}

# Export branches
gh api "repos/$Owner/$Repo/branches?per_page=100" |
    Out-File "$Evidence\branches.json" -Encoding utf8
if ($LASTEXITCODE -ne 0) { throw "Branches export failed." }

# Export releases and tags
gh api "repos/$Owner/$Repo/releases?per_page=100" |
    Out-File "$Evidence\releases.json" -Encoding utf8
if ($LASTEXITCODE -ne 0) { throw "Releases export failed." }

gh api "repos/$Owner/$Repo/tags?per_page=100" |
    Out-File "$Evidence\tags.json" -Encoding utf8
if ($LASTEXITCODE -ne 0) { throw "Tags export failed." }

# Create a Git bundle containing all fetched branches and history
Set-Location $Repository

git bundle create $Bundle --all
if ($LASTEXITCODE -ne 0) { throw "Git history bundle creation failed." }

# Return to evidence directory
Set-Location $Base

# Create fresh ZIP
if (Test-Path $Zip) {
    Remove-Item $Zip -Force
}

Compress-Archive -Path "$Evidence\*" -DestinationPath $Zip -Force

# Finish
Write-Host "`nEXPORT COMPLETE" -ForegroundColor Green
Write-Host "Repository: $Repository"
Write-Host "Evidence folder: $Evidence"
Write-Host "Git history bundle: $Bundle"
Write-Host "ZIP archive: $Zip"

Invoke-Item $Zip
