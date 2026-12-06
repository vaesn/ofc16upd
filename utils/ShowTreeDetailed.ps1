function ShowTreeDetailed {
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)][string]$Path = '.',
        [int]$MaxDepth = 32,
        [switch]$ShowHidden,        # 含隐藏/系统文件
        [switch]$Ascii,             # 控制台不支持 Unicode 时用
        [switch]$NoFiles            # 只显示目录，不列文件
    )

    $root  = (Resolve-Path -LiteralPath $Path).Path
    $force = $ShowHidden.IsPresent

    $branchTee  = if ($Ascii) { '|-- ' } else { '├── ' }
    $branchLast = if ($Ascii) { '`-- ' } else { '└── ' }
    $pipeVert   = if ($Ascii) { '|   ' } else { '│   ' }
    $pipeSpace  = '    '

    function Format-Size {
        param([long]$Bytes)
        if     ($Bytes -ge 1GB) { '{0,10:N2} GB' -f ($Bytes / 1GB) }
        elseif ($Bytes -ge 1MB) { '{0,10:N2} MB' -f ($Bytes / 1MB) }
        elseif ($Bytes -ge 1KB) { '{0,10:N2} KB' -f ($Bytes / 1KB) }
        else                    { '{0,10} B'    -f $Bytes }
    }

    # 递归统计某目录的总字节数和总文件数（用于目录行显示）
    function Get-DirSize {
        param([string]$Dir)
        $bytes  = [long]0
        $nFiles = 0
        foreach ($f in Get-ChildItem -LiteralPath $Dir -File -Recurse -Force:$force -ErrorAction SilentlyContinue) {
            $bytes  += $f.Length
            $nFiles++
        }
        [pscustomobject]@{ Bytes = $bytes; Files = $nFiles }
    }

    function Walk {
        param([string]$Dir, [string]$Prefix, [int]$Depth)

        if ($Depth -gt $MaxDepth) { return }

        $all = @(Get-ChildItem -LiteralPath $Dir -Force:$force -ErrorAction SilentlyContinue |
                 Sort-Object @{ Expression = { -not $_.PSIsContainer } }, Name)

        if ($NoFiles) {
            $all = @($all | Where-Object { $_.PSIsContainer })
        }
        if ($all.Count -eq 0) { return }

        for ($i = 0; $i -lt $all.Count; $i++) {
            $isLast = ($i -eq $all.Count - 1)
            $br     = if ($isLast) { $branchLast } else { $branchTee }
            $item   = $all[$i]

            if ($item.PSIsContainer) {
                $s = Get-DirSize -Dir $item.FullName
                $summary = if ($s.Files -eq 0) { '(empty)' } else { '({0} files)' -f $s.Files }
                Write-Host ('{0}{1}{2}\  {3}  {4}' -f `
                    $Prefix, $br, $item.Name, (Format-Size $s.Bytes), $summary)
                $nextPrefix = $Prefix + $(if ($isLast) { $pipeSpace } else { $pipeVert })
                Walk -Dir $item.FullName -Prefix $nextPrefix -Depth ($Depth + 1)
            } else {
                $size = Format-Size $item.Length
                $date = $item.LastWriteTime.ToString('yyyy-MM-dd HH:mm')
                Write-Host ('{0}{1}{2}  {3}  {4}' -f `
                    $Prefix, $br, $item.Name, $size, $date)
            }
        }
    }

    # 根目录行
    $rootSize = Get-DirSize -Dir $root
    Write-Host ('{0}\  {1}  ({2} files)' -f `
        $root, (Format-Size $rootSize.Bytes), $rootSize.Files)
    Walk -Dir $root -Prefix '' -Depth 1
}