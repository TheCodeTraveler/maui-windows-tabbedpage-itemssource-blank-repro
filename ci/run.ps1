# Runs one case, clicks through the tabs with the mouse and checks what each page shows
param(
    [Parameter(Mandatory)][string]$Case,
    [Parameter(Mandatory)][ValidateSet('content', 'blank', 'crash')][string]$Expected
)

$ErrorActionPreference = 'Stop'
$output = "results"
New-Item -ItemType Directory -Force $output | Out-Null
Add-Type -AssemblyName System.Drawing, UIAutomationClient, UIAutomationTypes, WindowsBase
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class Native {
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int width, int height, uint flags);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr window);
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint flags, int x, int y, int data, IntPtr extra);
}
'@
[Native]::SetProcessDPIAware() | Out-Null

function Write-Log($text) { $text | Tee-Object -Append "$output/result.txt" | Write-Host }

function Find-Element($name, $controlType) {
    # UI Automation throws for an element that goes away while the page changes
    try {
        $root = [System.Windows.Automation.AutomationElement]::FromHandle($window)
        $condition = [System.Windows.Automation.AndCondition]::new(
            [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::NameProperty, $name),
            [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::ControlTypeProperty, $controlType))
        $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, $condition) |
            Where-Object { -not $_.Current.IsOffscreen -and -not $_.Current.BoundingRectangle.IsEmpty } | Select-Object -First 1
    }
    catch { $null }
}

function Wait-Element($name, $controlType, $seconds) {
    $deadline = (Get-Date).AddSeconds($seconds)
    while ((Get-Date) -lt $deadline -and -not $app.HasExited) {
        $element = Find-Element $name $controlType
        if ($element) { return $element }
        Start-Sleep -Milliseconds 500
    }
}

function Save-Picture($name) {
    if ($app.HasExited) { return }
    $bitmap = [System.Drawing.Bitmap]::new(640, 400)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    $graphics.CopyFromScreen(0, 0, 0, 0, $bitmap.Size)
    $bitmap.Save("$output/$name.png", [System.Drawing.Imaging.ImageFormat]::Png)
    $graphics.Dispose(); $bitmap.Dispose()
}

function Invoke-Click($element) {
    $bounds = $element.Current.BoundingRectangle
    [Native]::SetCursorPos([int]($bounds.X + $bounds.Width / 2), [int]($bounds.Y + $bounds.Height / 2)) | Out-Null
    Start-Sleep -Milliseconds 300
    [Native]::mouse_event(0x0002, 0, 0, 0, [IntPtr]::Zero)
    Start-Sleep -Milliseconds 80
    [Native]::mouse_event(0x0004, 0, 0, 0, [IntPtr]::Zero)
}

function Get-Shown($item) {
    $label = Wait-Element "Content of $item" ([System.Windows.Automation.ControlType]::Text) 8
    if ($app.HasExited) { return "crash" }
    if ($label) { "content" } else { "blank" }
}

$exe = Get-ChildItem bin/Release -Recurse -Filter Repro.exe | Select-Object -First 1
if (-not $exe) { throw "No Repro.exe found." }
$version = (Get-ChildItem $exe.DirectoryName -Filter Microsoft.Maui.Controls.dll | Select-Object -First 1).VersionInfo.ProductVersion
Write-Log "case=$Case expected=$Expected Microsoft.Maui.Controls=$version"

$env:REPRO_CASE = $Case
$app = Start-Process $exe.FullName -PassThru
$null = $app.Handle
try {
    $deadline = (Get-Date).AddSeconds(60)
    while ($app.MainWindowHandle -eq 0) {
        if ($app.HasExited -or (Get-Date) -gt $deadline) { throw "The app showed no window." }
        Start-Sleep -Milliseconds 500
        $app.Refresh()
    }
    $window = $app.MainWindowHandle
    [Native]::SetWindowPos($window, [IntPtr](-1), 0, 0, 640, 400, 0x0040) | Out-Null
    [Native]::SetForegroundWindow($window) | Out-Null
    Start-Sleep 3

    $first = Get-Shown "One"
    Write-Log "start: tab One shows: $first"
    Save-Picture "0-start"
    if ($first -ne "content") { throw "NOT AS EXPECTED: the first tab must show its content" }

    $results = @()
    foreach ($item in "Two", "Three", "One") {
        $tab = Wait-Element $item ([System.Windows.Automation.ControlType]::TabItem) 10
        if (-not $tab) { throw "Tab $item not found." }
        Invoke-Click $tab
        $shown = Get-Shown $item
        Write-Log "clicked tab ${item}: $shown"
        $results += $shown
        if ($shown -eq "crash") { Write-Log "exit code: 0x$('{0:X8}' -f $app.ExitCode)"; break }
        Save-Picture "$($results.Count)-tab-$item"
    }
}
finally {
    if (-not $app.HasExited) { Stop-Process -Id $app.Id }
    Get-WinEvent -FilterHashtable @{ LogName = 'Application'; ProviderName = '.NET Runtime', 'Application Error' } -MaxEvents 5 -ErrorAction SilentlyContinue |
        Where-Object { $_.Message -match 'Repro' } | ForEach-Object { Write-Log $_.Message }
}

$isAsExpected = if ($Expected -eq "crash") { $results -contains "crash" } else { @($results | Where-Object { $_ -ne $Expected }).Count -eq 0 }
if (-not $isAsExpected) { Write-Log "NOT AS EXPECTED: expected $Expected"; exit 1 }
Write-Log "AS EXPECTED: $Expected"
