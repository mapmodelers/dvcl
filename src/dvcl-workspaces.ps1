# dvcl-workspaces.ps1 - Workspaces panel data (what Diversion says of the repository's workspaces), run by
# the window in a background runspace. Output: { Files = @(); List; Ids; Heads; Log; Error } (Files: the
# window's job runner takes it as a raw result).
param([string]$Workspace)   # not $Root: DvclCore.ps1 resets $script:Root when loaded
$ErrorActionPreference = 'Stop'
try {
    . (Join-Path $PSScriptRoot 'DvclCore.ps1')
    $script:Root = $Workspace
    $script:Log = [System.IO.Path]::Combine($Workspace, '.dvcl', 'dvcl.log')
    $d = Get-WorkspaceData
    [pscustomobject]@{ Files = @(); List = $d.List; Ids = $d.Ids; Heads = $d.Heads; Log = $d.Log; Error = $null }
} catch { [pscustomobject]@{ Files = @(); List = @(); Ids = @{}; Heads = @{}; Log = @(); Error = ($_.Exception.Message + ' @ line ' + $_.InvocationInfo.ScriptLineNumber) } }
