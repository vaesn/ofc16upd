function ShowDirectoryTree {
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)][string]$Path = '.',
        [int]$MaxDepth = 32,
        [switch]$CountRecursive,   # 同时统计所有后代
        [switch]$ShowHidden,
        [switch]$Ascii             # 控制台不支持 Unicode 时用
    )

    $root  = (Resolve-Path -LiteralPath $Path).Path
    $force = $ShowHidden.IsPresent

    $branchTee  = if ($Ascii) { '|-- ' } else { '├── ' }
    $branchLast = if ($Ascii) { '`-- ' } else { '└── ' }
    $pipeVert   = if ($Ascii) { '|   ' } else { '│   ' }
    $pipeSpace  = '    '

    function Get-DirStats {
        param([string]$Dir)
        $files = @(Get-ChildItem -LiteralPath $Dir -File      -Force:$force -ErrorAction SilentlyContinue)
        $dirs  = @(Get-ChildItem -LiteralPath $Dir -Directory -Force:$force -ErrorAction SilentlyContinue)

        if ($CountRecursive) {
            $tf = $files.Count
            $td = $dirs.Count
            foreach ($d in $dirs) {
                $s = Get-DirStats -Dir $d.FullName
                $tf += $s.TotalFiles
                $td += $s.TotalDirs
            }
            [pscustomobject]@{ Files = $files.Count; Dirs = $dirs.Count; TotalFiles = $tf; TotalDirs = $td }
        } else {
            [pscustomobject]@{ Files = $files.Count; Dirs = $dirs.Count; TotalFiles = $files.Count; TotalDirs = $dirs.Count }
        }
    }

    function Format-Stats {
        param($S)
        if ($CountRecursive) {
            '[{0} 文件, {1} 子目录 | 递归 {2} 文件, {3} 子目录]' -f $S.Files, $S.Dirs, $S.TotalFiles, $S.TotalDirs
        } else {
            '[{0} 文件, {1} 子目录]' -f $S.Files, $S.Dirs
        }
    }

    function Walk {
        param([string]$Dir, [string]$Prefix, [int]$Depth)

        $dirs = @(Get-ChildItem -LiteralPath $Dir -Directory -Force:$force -ErrorAction SilentlyContinue |
                  Sort-Object Name)

        for ($i = 0; $i -lt $dirs.Count; $i++) {
            $isLast = ($i -eq $dirs.Count - 1)
            $br     = if ($isLast) { $branchLast } else { $branchTee }
            $stats  = Get-DirStats -Dir $dirs[$i].FullName
            Write-Host ('{0}{1}{2}/  {3}' -f $Prefix, $br, $dirs[$i].Name, (Format-Stats $stats))

            if ($Depth -lt $MaxDepth) {
                $nextPrefix = $Prefix + $(if ($isLast) { $pipeSpace } else { $pipeVert })
                Walk -Dir $dirs[$i].FullName -Prefix $nextPrefix -Depth ($Depth + 1)
            }
        }
    }

    $rootStats = Get-DirStats -Dir $root
    Write-Host ('{0}/  {1}' -f $root, (Format-Stats $rootStats))
    Walk -Dir $root -Prefix '' -Depth 1
}