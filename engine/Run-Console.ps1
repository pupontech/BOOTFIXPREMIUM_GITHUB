<#
  Run-Console.ps1 - text mode, for a PowerShell without WPF. The same steps as the window: it reads
  gui\steps.json and uses the window's own logic module (gui\Gui.Core.psm1, no WPF in it), so both
  front ends start the same scripts with the same arguments and apply the same exit-code rules.
  The scripts keep asking their own questions; what the operator types is passed on as typed.
  Windows PowerShell 5.1, pure ASCII, no BOM.
#>
param([string]$ToolRoot = (Split-Path -Parent $PSScriptRoot))
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..\gui\Gui.Core.psm1') -Force
Import-Module (Join-Path $PSScriptRoot '..\gui\Gui.Tool.psm1') -Force
$catalogPath = Join-Path $PSScriptRoot '..\gui\steps.json'

function Read-Line {
    param([string]$Text)
    Write-Host ($Text + ' ') -NoNewline
    return ([string](Read-Host)).Trim()
}

function Read-Ask {
    # A question from the catalog's "Asks", as text. Nothing is switched on by pressing Enter.
    param($Session, [string]$Name)
    $def = Get-GuiAsk -Session $Session -Name $Name
    $values = @{}
    Write-Host ''
    Write-Host ('--- ' + $def.Title + ' ---')
    Write-Host $def.Message
    $accepted = $true
    $sets = [string](Get-GuiProp $def 'Sets' '')
    if ($sets) {
        $accepted = (Read-Line ([string](Get-GuiProp $def 'AcceptText' 'Continue') + '? [y/N]')) -eq 'y'
        $values[$sets] = $accepted
    }
    foreach ($c in @(ConvertTo-GuiItems (Get-GuiProp $def 'Checks' $null))) {
        $dep = [string](Get-GuiProp $c 'DependsOn' '')
        $values[[string]$c.Key] = $accepted -and (-not $dep -or $values[$dep]) -and ((Read-Line ([string]$c.Text + '? [y/N]')) -eq 'y')
    }
    $inp = Get-GuiProp $def 'Input' $null
    if ($inp) { $values[[string]$inp.Key] = $(if ($accepted) { (Read-Line ([string]$inp.Label + ' (Enter = none):')).Trim('"') } else { '' }) }
    Set-GuiAnswer -Session $Session -Ask $Name -Values $values
}

function Invoke-Child {
    # Shows the script's output as it comes and hands over the operator's typed answers.
    param($Session, $Action)
    $child = Start-GuiChild -ScriptPath $Action.ScriptPath -ArgumentList $Action.Args -WorkingDirectory $Session.ToolRoot
    try {
        while ($true) {
            $u = Update-GuiChild -Child $child
            foreach ($l in $u.Lines) { if ($l -ne '[GUI sent a prompt response]') { Write-Host $l } }
            Update-GuiCapture -Session $Session -Action $Action -Lines $u.Lines
            if ($u.Exited) { return [int]$u.ExitCode }
            $p = Get-GuiPendingPrompt -Child $child -Catalog $Session.Catalog -Call $Action.Call
            if ($p -and $p.Kind -eq 'Known') { Send-GuiAnswer -Child $child -Text (Read-Line $p.Text) }
            Start-Sleep -Milliseconds 100
        }
    } finally { $child.Process.Dispose() }
}

$saved = Set-GuiConsoleEncoding
$code = 0
try {
    $modes = @(Get-GuiModes (Get-GuiCatalog -Path $catalogPath))
    Write-Host ''
    Write-Host 'BootFix (text mode)'
    for ($i = 0; $i -lt $modes.Count; $i++) { Write-Host ('  ' + ($i + 1) + '. ' + $modes[$i].Label + ' - ' + $modes[$i].Description) }
    Write-Host '  0. Quit'
    $n = 0
    if (-not [int]::TryParse((Read-Line 'Choose a number:'), [ref]$n) -or $n -lt 1 -or $n -gt $modes.Count) { Write-Host 'Nothing was run.'; exit 0 }

    $session = New-GuiSession -Mode $modes[$n - 1].Name -ToolRoot $ToolRoot -CatalogPath $catalogPath -Interactive
    while ($a = Get-GuiNextAction -Session $session) {
        if ($a.Kind -eq 'Ask') { Read-Ask $session $a.Ask; continue }
        Write-Host ''
        Write-Host ('=== Step ' + $a.StepId + ': ' + $a.Title + ' ===')
        try { $rc = Invoke-Child $session $a }
        catch { Complete-GuiLaunchFailure -Session $session -Action $a -Message $_.Exception.Message; continue }
        $null = Complete-GuiAction -Session $session -Action $a -ExitCode $rc
        $null = Save-GuiSession $session
    }
    Write-Host ''
    Write-Host '=== Summary ==='
    foreach ($r in $session.Results) { Write-Host ('  Step ' + $r.StepId + ' ' + $r.Title + ': ' + $r.Status + $(if ($r.Message) { ' - ' + $r.Message } else { '' })) }
    if ($session.Stopped) { Write-Host ('Stopped: ' + $session.StopMessage) }
    foreach ($r in @(Get-GuiResultItems -Session $session)) { Write-Host ($r.Label + ': ' + $r.Value) }
    $code = Get-GuiFinalStatus $session
} finally { Restore-GuiConsoleEncoding $saved }
exit $code
