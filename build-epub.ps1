param(
    [string[]]$SourceDirs = @(
        ".\books",
        ".\characters",
        ".\weapons",
        ".\artifacts",
        ".\reading",
        ".\gliders",
        ".\outfits",
        ".\bestiary",
        ".\goods",
        ".\furniture",
        ".\lunar-arcanum",
        ".\namecards",
        ".\weapon-appearance",
        ".\geography-domains",
        ".\miliastra-wonderland",
        ".\imaginarium-theater",
        ".\genius-invokation",
        ".\achievements"
    ),
    [string]$OutputDir = ".\output"
)

# epub 里显示的标题（目录名保持英文，便于排序与脚本处理）
$TitleMap = @{
    "books"      = "书籍"
    "characters" = "角色"
    "weapons"    = "武器"
    "artifacts"  = "圣遗物"
    "taskitems"  = "任务道具"
    "gliders"    = "风之翼"
    "outfits"    = "衣装"
    "bestiary"   = "生物志"
    "goods"      = "物产志"
    "maptext"    = "地图文本"
    "furniture"  = "尘歌壶家具"
    "tarot"      = "月谕圣牌"
    "namecards"  = "名片"
    "weaponskins" = "武器外观"
    "geodomains" = "地理志·秘境"
    # 现用目录名（旧名保留在上面，避免老调用报错）
    "reading"             = "阅读物"
    "lunar-arcanum"       = "月谕圣牌"
    "weapon-appearance"   = "武器外观"
    "geography-domains"   = "地理志·秘境"
    "miliastra-wonderland" = "千星奇域"
    "imaginarium-theater" = "幻想真境剧诗"
    "genius-invokation"   = "七圣召唤"
    "achievements"         = "成就"
}

if (-not (Get-Command pandoc -ErrorAction SilentlyContinue)) {
    Write-Error "未找到 pandoc，请先安装并加入 PATH"
    exit 1
}

if (-not (Test-Path $OutputDir)) {
    New-Item -ItemType Directory -Path $OutputDir | Out-Null
}

foreach ($dir in $SourceDirs) {

    if (-not (Test-Path $dir)) {
        Write-Warning "目录不存在，跳过: $dir"
        continue
    }

    $bookName = Split-Path $dir -Leaf

    $title = $bookName
    if ($TitleMap.ContainsKey($bookName)) {
        $title = $TitleMap[$bookName]
    }

    $outputFile = Join-Path $OutputDir ($bookName + ".epub")

    Write-Host "正在处理: $bookName ($title)"

    $mdFiles = Get-ChildItem -Path $dir -Filter *.md -File |
               Sort-Object Name

    # 图鉴顺序：与 PDF 共用 _order.json（版本从旧到新 + 游戏内 ID），有则优先用，
    # 否则保持文件名排序。缺这一步会让书籍/角色等卷的目录顺序与 PDF 不一致。
    $orderFile = "C:\Users\Administrator\WorkBuddy\2026-11-20-14-15-02\_order.json"
    if ((Test-Path $orderFile) -and $mdFiles.Count -gt 0) {
        $order = Get-Content $orderFile -Raw -Encoding UTF8 | ConvertFrom-Json
        $names = $order.$bookName
        if ($names) {
            $byName = @{}
            foreach ($f in $mdFiles) { $byName[$f.Name] = $f }
            $ordered = @()
            foreach ($n in $names) {
                if ($byName.ContainsKey($n)) {
                    $ordered += $byName[$n]
                    $byName.Remove($n)
                }
            }
            $rest = $byName.Values | Sort-Object Name
            $mdFiles = @($ordered) + @($rest)
        }
    }

    if ($mdFiles.Count -eq 0) {
        Write-Warning "没有 md 文件: $dir"
        continue
    }

    $fileList = $mdFiles | ForEach-Object { $_.FullName }

    # 封面：兼容 png/jpg/jpeg（阅读物用的是 cover.jpg，之前只认 png 导致封面没进包）
    $coverPath = $null
    foreach ($cn in @("cover.png", "cover.jpg", "cover.jpeg")) {
        $cand = Join-Path (Join-Path $dir "images") $cn
        if (Test-Path $cand) { $coverPath = $cand; break }
    }

    $coverArg = @()
    if ($coverPath) {
        Write-Host "使用封面: $coverPath"
        $coverArg = @("--epub-cover-image=$coverPath")
    }

    $arguments = @()
    $arguments += $fileList
    $arguments += "-o"
    $arguments += $outputFile
    $arguments += "--toc"
    # 阅读物有「国家 → 区域 → 地点」三级正文标题，需 4 级目录才与 PDF 书签一致；
    # 其余各卷正文只有三级，保持 3 级
    if ($bookName -eq "reading") {
        $arguments += "--toc-depth=5"
    } else {
        $arguments += "--toc-depth=3"
    }
    $arguments += "--embed-resources"
    $arguments += "--resource-path=$dir"
    $arguments += "--metadata=title=$title"
    $arguments += "--metadata=lang=zh-CN"
    # 关闭波浪号/脱字符的 markdown 语法（~x~ 会变下标、~~x~~ 会变删除线），保留原文
    # hard_line_breaks：与 PDF 一致 —— PDF 版式里 md 的每个换行都独立成行，EPUB 若按软换行合并就与 PDF 不对应
    $arguments += "--from=markdown-subscript-superscript-strikeout+hard_line_breaks"

    # 阅读物：02-其他文本单文件近 1.6MB，整卷压在一个 ch 里会让阅读器分页/目录定位错乱，
    # 按 h2（道具名 / 国家）拆分，目录锚点落到具体文件
    if ($bookName -eq "reading") {
        $arguments += "--split-level=2"
    }

    if ($coverArg.Count -gt 0) {
        $arguments += $coverArg
    }
    
    & pandoc @arguments

    if ($LASTEXITCODE -eq 0) {
        Write-Host "生成成功: $outputFile" -ForegroundColor Green
    } else {
        Write-Host "生成失败: $bookName" -ForegroundColor Red
    }
}

Write-Host "全部处理完成"