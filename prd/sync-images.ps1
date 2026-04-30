param(
    [string]$GcpProject = "qb-pos-prd",
    [string]$GcpRepo = "qb-pos-prd-repo",
    [string]$GcpLocation = "asia-east1",
    [string]$SrcRegistry = "sas-registry.protech.com.tw/qb",
    [array]$Images = @("basecamp", "admin", "core", "qburgersap")   
)

Write-Host "GCP 認證..." -ForegroundColor Green
$loginChoice = Read-Host "使用瀏覽器登入(1) 或 JSON 金鑰(2)？"

if ($loginChoice -eq "1") {
    gcloud auth login
}
else {
    $jsonPath = Read-Host "請輸入 JSON 金鑰路徑"
    if (Test-Path $jsonPath) {
        gcloud auth activate-service-account --key-file="$jsonPath"
    } 
    else {
        Write-Error "金鑰檔案不存在"
        exit
    }
}

gcloud config set project $GcpProject | Out-Null

Write-Host "開始同步映像檔..." -ForegroundColor Yellow
$logPath = "sync-log.txt"
Clear-Content -Path $logPath -ErrorAction SilentlyContinue
$resultTable = @()

foreach ($image in $Images) {

    Write-Host "處理 $image..." -ForegroundColor Cyan

    $tag = Read-Host "請輸入 $image 對應的 tag"
    if (-not $tag) {
        Write-Error "未輸入 $image 的 tag，略過"
        Add-Content -Path $logPath -Value "$image 無 tag，略過"
        $resultTable += [PSCustomObject]@{ 映像 = $image; Tag = "(無)"; 狀態 = "略過" }
        continue
    }

    $srcImage = "$SrcRegistry/${image}:${tag}"
    $dstImage = "$GcpLocation-docker.pkg.dev/$GcpProject/$GcpRepo/${image}:${tag}"

  
     Write-Host "拉取: $srcImage"

       $pullResult = docker pull $srcImage 2>&1
       if ($LASTEXITCODE -ne 0) 
       {
          Write-Error "拉取失敗: $srcImage"
          Add-Content -Path $logPath -Value "${image}:${tag} 拉取失敗: $pullResult"
           $resultTable += [PSCustomObject]@{ 映像 = $image; Tag = $tag; 狀態 = "拉取失敗" }
          continue
       }


        Write-Host "標記: $dstImage"
        docker tag $srcImage $dstImage


            $confirm = Read-Host "是否推送 $dstImage？(Y/n)"
          if ($confirm -ne "n") {
        Write-Host "推送: $dstImage"
        $pushResult = docker push $dstImage 2>&1
        if ($LASTEXITCODE -ne 0) {
            Write-Error "推送失敗: $dstImage"
            Add-Content -Path $logPath -Value "{$image}:$tag 推送失敗: $pushResult"
            $resultTable += [PSCustomObject]@{ 映像 = $image; Tag = $tag; 狀態 = "推送失敗" }
            continue
        }

        Add-Content -Path $logPath -Value "{$image}:$tag 同步成功"
        $resultTable += [PSCustomObject]@{ 映像 = $image; Tag = $tag; 狀態 = "同步成功" }
        Write-Host "完成 {$image}:$tag" -ForegroundColor Green
        } else {
          Write-Host "跳過推送 {$image}:$tag"
        $resultTable += [PSCustomObject]@{ 映像 = $image; Tag = $tag; 狀態 = "跳過推送" }
       }
 
}

Write-Host "`n結果總覽：" -ForegroundColor Yellow
Write-Host ("{0,-12}{1,-20}{2}" -f "映像", "Tag", "狀態")
Write-Host ("=" * 50)

foreach ($row in $resultTable) {
    Write-Host ("{0,-12}{1,-20}{2}" -f $row.映像, $row.Tag, $row.狀態)
}


Write-Host "同步完成！結果請見 sync-log.txt" -ForegroundColor Green
Read-Host "按 Enter 鍵結束..."
