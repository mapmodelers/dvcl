# dvcl-incoming.ps1 - the files of the branch's commits newer than the workspace, run by the window in a
# background runspace. Output: { Files = @(); Rows; Error } (Files: the window's job runner takes it as a raw result)
param([string]$Workspace, [string]$WsCommit)   # not $Root: DvclCore.ps1 resets $script:Root when loaded
$ErrorActionPreference = 'Stop'
try {
    . (Join-Path $PSScriptRoot 'DvclCore.ps1')
    $script:Root = $Workspace
    $script:Log = [System.IO.Path]::Combine($Workspace, '.dvcl', 'dvcl.log')
    $rows = @(Incoming-Detail $WsCommit)
    [pscustomobject]@{ Files = @(); Rows = $rows; Error = $null }
} catch { [pscustomobject]@{ Files = @(); Rows = @(); Error = ($_.Exception.Message + ' @ line ' + $_.InvocationInfo.ScriptLineNumber) } }
