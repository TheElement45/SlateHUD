[CmdletBinding()]
param(
    [string]$Mode = '',
    [string]$DesktopPath = '',
    [string]$RegistryPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons',
    [string]$StatePath = '',
    [switch]$NoNotify
)

$ErrorActionPreference = 'Stop'

if ($PSBoundParameters.ContainsKey('DesktopPath') -or $PSBoundParameters.ContainsKey('RegistryPath')) {
    $NoNotify = $true
}

$subkeys = @('NewStartPanel', 'ClassicStartMenu')
$guids = @(
    '{20D04FE0-3AEA-1069-A2D8-08002B30309D}', # This PC
    '{645FF040-5081-101B-9F08-00AA002F954E}'  # Recycle Bin
)

function Get-RegistryDwordState([string]$subPath, [string]$name) {
    if (-not (Test-Path -LiteralPath $subPath)) { return 'absent' }
    $prop = Get-ItemProperty -LiteralPath $subPath -Name $name -ErrorAction SilentlyContinue
    if ($null -eq $prop) { return 'absent' }
    $val = $prop.$name
    if ($null -eq $val) { return 'absent' }
    return ([int]$val).ToString()
}

function Invoke-DesktopShellRefresh([string]$desktopDir) {
    if (-not ('SlateHUD.DesktopRefresh' -as [type])) {
        $code = @'
using System;
using System.Runtime.InteropServices;
using System.Text;

namespace SlateHUD
{
    public static class DesktopRefresh
    {
        private const int CSIDL_DESKTOP = 0x0000;
        private const int SHCNE_UPDATEDIR = 0x00001000;
        private const uint SHCNF_IDLIST = 0x0000;
        private const uint SHCNF_PATHW = 0x0005;
        private const uint WM_COMMAND = 0x0111;
        private const int IDM_REFRESH = 0x7103;

        private delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);

        [DllImport("shell32.dll")]
        private static extern int SHGetSpecialFolderLocation(IntPtr hwndOwner, int nFolder, out IntPtr ppidl);

        [DllImport("shell32.dll")]
        private static extern void SHChangeNotify(int wEventId, uint uFlags, IntPtr dwItem1, IntPtr dwItem2);

        [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
        private static extern void SHChangeNotify(int wEventId, uint uFlags, [MarshalAs(UnmanagedType.LPWStr)] string dwItem1, IntPtr dwItem2);

        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern IntPtr FindWindow(string lpClassName, string lpWindowName);

        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern IntPtr FindWindowEx(IntPtr hwndParent, IntPtr hwndChildAfter, string lpszClass, string lpszWindow);

        [DllImport("user32.dll")]
        private static extern bool EnumWindows(EnumWindowsProc lpEnumFunc, IntPtr lParam);

        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern int GetClassName(IntPtr hWnd, StringBuilder lpClassName, int nMaxCount);

        [DllImport("user32.dll")]
        private static extern bool PostMessage(IntPtr hWnd, uint Msg, IntPtr wParam, IntPtr lParam);

        private static IntPtr FindShellDefView()
        {
            IntPtr progman = FindWindow("Progman", null);
            if (progman != IntPtr.Zero)
            {
                IntPtr defView = FindWindowEx(progman, IntPtr.Zero, "SHELLDLL_DefView", null);
                if (defView != IntPtr.Zero)
                {
                    return defView;
                }
            }

            IntPtr found = IntPtr.Zero;
            EnumWindows(delegate(IntPtr hWnd, IntPtr lParam)
            {
                StringBuilder sb = new StringBuilder(64);
                if (GetClassName(hWnd, sb, sb.Capacity) > 0 && sb.ToString() == "WorkerW")
                {
                    IntPtr child = FindWindowEx(hWnd, IntPtr.Zero, "SHELLDLL_DefView", null);
                    if (child != IntPtr.Zero)
                    {
                        found = child;
                        return false;
                    }
                }
                return true;
            }, IntPtr.Zero);
            return found;
        }

        public static void Refresh(string desktopPath)
        {
            IntPtr pidl = IntPtr.Zero;
            try
            {
                if (SHGetSpecialFolderLocation(IntPtr.Zero, CSIDL_DESKTOP, out pidl) == 0 && pidl != IntPtr.Zero)
                {
                    SHChangeNotify(SHCNE_UPDATEDIR, SHCNF_IDLIST, pidl, IntPtr.Zero);
                }
            }
            finally
            {
                if (pidl != IntPtr.Zero)
                {
                    Marshal.FreeCoTaskMem(pidl);
                }
            }

            if (!string.IsNullOrEmpty(desktopPath))
            {
                SHChangeNotify(SHCNE_UPDATEDIR, SHCNF_PATHW, desktopPath, IntPtr.Zero);
            }

            IntPtr defView = FindShellDefView();
            if (defView != IntPtr.Zero)
            {
                PostMessage(defView, WM_COMMAND, new IntPtr(IDM_REFRESH), IntPtr.Zero);
            }
        }
    }
}
'@
        Add-Type -TypeDefinition $code
    }
    [SlateHUD.DesktopRefresh]::Refresh($desktopDir)
}

try {
    if ($Mode -ne 'Hide' -and $Mode -ne 'Show') {
        throw 'Mode must be Hide or Show.'
    }

    $effectiveStatePath = if ($StatePath) {
        $StatePath
    } elseif ($env:LOCALAPPDATA) {
        Join-Path $env:LOCALAPPDATA 'SlateHUD\Cache\desktop-tidy-state.txt'
    } else {
        Join-Path $PSScriptRoot 'Cache\desktop-tidy-state.txt'
    }

    $effectiveDesktop = if ($DesktopPath) {
        $DesktopPath
    } else {
        $d = [Environment]::GetFolderPath('Desktop')
        if (-not $d -and $env:USERPROFILE) { $d = Join-Path $env:USERPROFILE 'Desktop' }
        $d
    }

    if ($Mode -eq 'Hide') {
        if (-not [IO.File]::Exists($effectiveStatePath)) {
            $stateDir = [IO.Path]::GetDirectoryName($effectiveStatePath)
            if ($stateDir) {
                [void][IO.Directory]::CreateDirectory($stateDir)
            }
            $lines = [Collections.Generic.List[string]]::new()
            foreach ($sub in $subkeys) {
                $subPath = Join-Path $RegistryPath $sub
                foreach ($guid in $guids) {
                    $stateVal = Get-RegistryDwordState $subPath $guid
                    $lines.Add($sub + '|' + $guid + '=' + $stateVal)
                }
            }
            $tmp = $effectiveStatePath + '.tmp'
            try {
                [IO.File]::WriteAllText($tmp, ($lines -join "`r`n") + "`r`n", [Text.UTF8Encoding]::new($false))
                if ([IO.File]::Exists($effectiveStatePath)) {
                    [IO.File]::Delete($tmp)
                } else {
                    [IO.File]::Move($tmp, $effectiveStatePath)
                }
            } finally {
                if ([IO.File]::Exists($tmp)) {
                    [IO.File]::Delete($tmp)
                }
            }
        }

        foreach ($sub in $subkeys) {
            $subPath = Join-Path $RegistryPath $sub
            if (-not (Test-Path -LiteralPath $subPath)) {
                New-Item -Path $subPath -Force | Out-Null
            }
            foreach ($guid in $guids) {
                New-ItemProperty -LiteralPath $subPath -Name $guid -Value 1 -PropertyType DWord -Force | Out-Null
            }
        }
    } else {
        if ([IO.File]::Exists($effectiveStatePath)) {
            $saved = @{}
            foreach ($line in [IO.File]::ReadAllLines($effectiveStatePath)) {
                if ($line -match '^([^|=]+)\|([^=]+)=(.*)$') {
                    $saved[$Matches[1] + '|' + $Matches[2]] = $Matches[3].Trim()
                }
            }
            foreach ($sub in $subkeys) {
                $subPath = Join-Path $RegistryPath $sub
                foreach ($guid in $guids) {
                    $key = $sub + '|' + $guid
                    $target = if ($saved.ContainsKey($key)) { $saved[$key] } else { '0' }
                    if ($target -eq 'absent') {
                        if (Test-Path -LiteralPath $subPath) {
                            $existing = Get-ItemProperty -LiteralPath $subPath -Name $guid -ErrorAction SilentlyContinue
                            if ($null -ne $existing -and $null -ne $existing.$guid) {
                                Remove-ItemProperty -LiteralPath $subPath -Name $guid -ErrorAction SilentlyContinue
                            }
                        }
                    } else {
                        $intVal = 0
                        if (-not [int]::TryParse($target, [ref]$intVal)) { $intVal = 0 }
                        if (-not (Test-Path -LiteralPath $subPath)) {
                            New-Item -Path $subPath -Force | Out-Null
                        }
                        New-ItemProperty -LiteralPath $subPath -Name $guid -Value $intVal -PropertyType DWord -Force | Out-Null
                    }
                }
            }
            [IO.File]::Delete($effectiveStatePath)
        } else {
            foreach ($sub in $subkeys) {
                $subPath = Join-Path $RegistryPath $sub
                if (-not (Test-Path -LiteralPath $subPath)) {
                    New-Item -Path $subPath -Force | Out-Null
                }
                foreach ($guid in $guids) {
                    New-ItemProperty -LiteralPath $subPath -Name $guid -Value 0 -PropertyType DWord -Force | Out-Null
                }
            }
        }
    }

    if ($effectiveDesktop) {
        $mask = [IO.FileAttributes]::Hidden -bor [IO.FileAttributes]::System
        foreach ($folderName in @('Apps', 'Games')) {
            $dir = Join-Path $effectiveDesktop $folderName
            if (-not [IO.Directory]::Exists($dir)) { continue }
            $attrs = [IO.File]::GetAttributes($dir)
            if ($Mode -eq 'Hide') {
                $newAttrs = $attrs -bor $mask
            } else {
                $newAttrs = $attrs -band (-bnot $mask)
            }
            if ($newAttrs -ne $attrs) {
                [IO.File]::SetAttributes($dir, $newAttrs)
            }
        }
    }

    if (-not $NoNotify) {
        Invoke-DesktopShellRefresh $effectiveDesktop
    }

    Write-Output 'TIDY:OK'
    exit 0
} catch {
    $raw = if ($_.Exception -and $_.Exception.Message) { $_.Exception.Message } else { 'unknown error' }
    $msg = ($raw -replace '[^\x20-\x7E]', ' ') -replace '\s+', ' '
    $msg = $msg.Trim()
    if ($msg.Length -gt 120) { $msg = $msg.Substring(0, 117) + '...' }
    if (-not $msg) { $msg = 'unknown error' }
    [Console]::Error.WriteLine($msg)
    Write-Output ('TIDY:FAILED ' + $msg)
    exit 1
}
