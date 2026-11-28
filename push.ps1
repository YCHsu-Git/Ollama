param(
    [string]$Repo = "superyc1121/ollama",
    [string]$Tag = "latest"
)
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

docker info *> $null
if ($LASTEXITCODE -ne 0) { throw "Docker daemon 未啟動，請先開啟 Docker Desktop" }

# 優先使用環境變數 DOCKER_PAT（Docker Hub Access Token）免互動登入；否則走互動式登入
if ($env:DOCKER_PAT) {
    $env:DOCKER_PAT | docker login -u superyc1121 --password-stdin
} else {
    docker login
}
if ($LASTEXITCODE -ne 0) { throw "docker login 失敗" }

docker build -t "${Repo}:${Tag}" .
if ($LASTEXITCODE -ne 0) { throw "build 失敗" }

docker push "${Repo}:${Tag}"
if ($LASTEXITCODE -ne 0) { throw "push 失敗" }

Write-Host "完成：docker pull ${Repo}:${Tag}"
