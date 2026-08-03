param(
    [string]$InputDir = "book",
    [string]$OutputDir = "slides/generated",
    [string]$Format = "html",
    [switch]$SkipRender,
    [switch]$SplitH3
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

if (-not (Test-Path $InputDir)) {
    throw "Input directory not found: $InputDir"
}

New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null

$chapterFiles = Get-ChildItem -Path $InputDir -Filter "*.md" | Sort-Object Name
if (-not $chapterFiles) {
    throw "No markdown files found in $InputDir"
}

foreach ($file in $chapterFiles) {
    $raw = Get-Content -Path $file.FullName -Raw

    # Convert chapter markdown to slide markdown:
    # - Keep first H1 as title slide
    # - Split every H2 into a new slide
    $slideBody = [regex]::Replace($raw, "(?m)^## ", "`n---`n## ")
    if ($SplitH3) {
        # Optional finer split for dense chapters.
        $slideBody = [regex]::Replace($slideBody, "(?m)^### ", "`n---`n### ")
    }

    $frontMatter = @(
        "---",
        "marp: true",
        "theme: default",
        "paginate: true",
        "size: 16:9",
        "style: |",
        "  section { font-size: 24px; line-height: 1.22; padding: 52px 60px; }",
        "  section h1 { font-size: 1.45em; }",
        "  section h2 { font-size: 1.2em; }",
        "  section h3 { font-size: 1.05em; }",
        "  section pre { font-size: 0.58em; white-space: pre-wrap; word-break: break-word; }",
        "  section code { font-size: 0.9em; }",
        "  section ul, section ol { margin-top: 0.25em; }",
        "---",
        ""
    ) -join [Environment]::NewLine

    $outSlideMd = Join-Path $OutputDir ($file.BaseName + ".slides.md")
    Set-Content -Path $outSlideMd -Value ($frontMatter + $slideBody) -Encoding utf8
}

# Build one full-deck slide markdown that chains all chapters.
$bookFrontMatter = @(
    "---",
    "marp: true",
    "theme: default",
    "paginate: true",
    "size: 16:9",
    "style: |",
    "  section { font-size: 24px; line-height: 1.22; padding: 52px 60px; }",
    "  section h1 { font-size: 1.45em; }",
    "  section h2 { font-size: 1.2em; }",
    "  section h3 { font-size: 1.05em; }",
    "  section pre { font-size: 0.58em; white-space: pre-wrap; word-break: break-word; }",
    "  section code { font-size: 0.9em; }",
    "---",
    "",
    "# Azure for .NET Book",
    "",
    "Presentation complete - tous les chapitres",
    ""
) -join [Environment]::NewLine

$allSlidesParts = New-Object System.Collections.Generic.List[string]
$allSlidesParts.Add($bookFrontMatter)

foreach ($file in $chapterFiles) {
    $raw = Get-Content -Path $file.FullName -Raw
    $slideBody = [regex]::Replace($raw, "(?m)^## ", "`n---`n## ")
    if ($SplitH3) {
        $slideBody = [regex]::Replace($slideBody, "(?m)^### ", "`n---`n### ")
    }

    $allSlidesParts.Add("`n---`n")
    $allSlidesParts.Add(("# {0}" -f $file.BaseName))
    $allSlidesParts.Add("`n---`n")
    $allSlidesParts.Add($slideBody)
}

$allSlidesPath = Join-Path $OutputDir "All-Chapters.slides.md"
Set-Content -Path $allSlidesPath -Value (($allSlidesParts -join [Environment]::NewLine)) -Encoding utf8

# Build a simple HTML index to navigate chapter slides.
$indexLines = @(
    '<!doctype html>',
    '<html lang="fr">',
    '<head>',
    '  <meta charset="utf-8" />',
    '  <meta name="viewport" content="width=device-width, initial-scale=1" />',
    '  <title>Azure for .NET Book - Slides</title>',
    '  <style>',
    '    body { font-family: Segoe UI, Arial, sans-serif; margin: 2rem; line-height: 1.4; }',
    '    h1 { margin-bottom: 0.5rem; }',
    '    p { color: #444; }',
    '    ul { padding-left: 1.2rem; }',
    '    li { margin: 0.4rem 0; }',
    '    a { text-decoration: none; }',
    '    a:hover { text-decoration: underline; }',
    '    .meta { color: #666; font-size: 0.9rem; margin-left: 0.4rem; }',
    '  </style>',
    '</head>',
    '<body>',
    '  <h1>Azure for .NET Book - Slides</h1>',
    '  <p>Navigation chapitre par chapitre. Ouvrir le lien HTML pour le mode slide.</p>',
    '  <ul>'
)

foreach ($file in $chapterFiles) {
    $base = $file.BaseName
    $title = $base

    $firstLine = Get-Content -Path $file.FullName -TotalCount 1
    if ($firstLine -and $firstLine.StartsWith("# ")) {
        $title = $firstLine.Substring(2).Trim()
    }

    $htmlFile = "$base.html"
    $mdFile = "$base.slides.md"
    $indexLines += ('    <li><a href="{0}">{1} - {2}</a><span class="meta">(source: <a href="{3}">{3}</a>)</span></li>' -f $htmlFile, $base, $title, $mdFile)
}

$indexLines += '    <li><strong><a href="All-Chapters.html">All-Chapters - Livre complet (slides continues)</a></strong><span class="meta">(source: <a href="All-Chapters.slides.md">All-Chapters.slides.md</a>)</span></li>'

$indexLines += @(
    '  </ul>',
    '</body>',
    '</html>'
)

$indexPath = Join-Path $OutputDir "index.html"
Set-Content -Path $indexPath -Value ($indexLines -join [Environment]::NewLine) -Encoding utf8

if ($SkipRender) {
    Write-Host "Slide markdown files generated in: $OutputDir"
    Write-Host "Index generated: $indexPath"
    exit 0
}

$marpCmd = Get-Command marp -ErrorAction SilentlyContinue
if (-not $marpCmd) {
    Write-Host "Marp CLI not found in PATH."
    Write-Host "Install with: npm i -g @marp-team/marp-cli"
    Write-Host "Then rerun this script."
    exit 0
}

$slideMdFiles = Get-ChildItem -Path $OutputDir -Filter "*.slides.md"
foreach ($slideMd in $slideMdFiles) {
    switch ($Format.ToLowerInvariant()) {
        "html" {
            marp $slideMd.FullName --html --output ($slideMd.FullName -replace "\.slides\.md$", ".html")
        }
        "pdf" {
            marp $slideMd.FullName --pdf --allow-local-files --output ($slideMd.FullName -replace "\.slides\.md$", ".pdf")
        }
        "pptx" {
            marp $slideMd.FullName --pptx --allow-local-files --output ($slideMd.FullName -replace "\.slides\.md$", ".pptx")
        }
        default {
            throw "Unsupported format: $Format. Use html, pdf, or pptx."
        }
    }
}

Write-Host "Slides generated in: $OutputDir"
