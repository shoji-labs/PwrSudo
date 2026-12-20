
function global:Test-IsUnix
{
  <#
  .SYNOPSIS
    Returns $true on macOS and Linux, $false on Windows.

  .LINK
    https://shoji-labs.github.io/docs/pwrsudo/test-isunix
  #>
  [CmdletBinding(HelpUri = 'https://shoji-labs.github.io/docs/pwrsudo/test-isunix')]
  param()

  return (($PSVersionTable.PSEdition -eq 'Core') -and ($PSVersionTable.Platform -eq 'Unix'))
}

function global:Test-IsAdmin
{
  <#
  .SYNOPSIS
    Returns $true when the session runs elevated: as root on macOS and Linux, as an Administrator on Windows.

  .LINK
    https://shoji-labs.github.io/docs/pwrsudo/test-isadmin
  #>
  [CmdletBinding(HelpUri = 'https://shoji-labs.github.io/docs/pwrsudo/test-isadmin')]
  param()

  if (Test-IsUnix) {
    return ((id -u) -eq 0)
  } else {
    $wi = [System.Security.Principal.WindowsIdentity]::GetCurrent()
    $wp = New-Object 'System.Security.Principal.WindowsPrincipal' $wi
    $wp.IsInRole("Administrators") -eq 1
  }
}

function global:Open-Elevated
{
  <#
  .SYNOPSIS
    Starts a program elevated, in a new process. Alias: elevate.

  .DESCRIPTION
    The first argument is the program and the rest are its arguments. When the session is not
    elevated, the program starts through the "runas" verb, which shows the elevation prompt; when
    it already is, the program runs in place.

  .PARAMETER wait
    Wait for the elevated process to exit.

  .EXAMPLE
    elevate notepad C:\Windows\System32\drivers\etc\hosts

  .LINK
    https://shoji-labs.github.io/docs/pwrsudo/open-elevated
  #>
  param([switch]$wait)
  # No [CmdletBinding()]: the program's arguments arrive in $args, which an advanced function rejects.
  $file, [string]$arguments = $args

  if (!(Test-IsAdmin))
  {
    $psi = New-Object System.Diagnostics.ProcessStartInfo $file
    $psi.Arguments = $arguments
    $psi.Verb = "runas"
    $p = [System.Diagnostics.Process]::Start($psi)
    if ($wait.IsPresent) { $p.WaitForExit() }
  }
  else
  {
    & $file $args
  }
}

function global:Enable-Execute-Elevated
{
  <#
  .SYNOPSIS
    Sets up sudo for PowerShell on Windows: installs gsudo and turns on its credential cache.

  .DESCRIPTION
    On Windows it elevates itself if needed, installs gsudo through Scoop (installing Scoop first
    when it is missing) and caches the elevation for 30 minutes, so that sudo prompts once per
    half hour. On macOS and Linux the native sudo is used and there is nothing to set up.

  .LINK
    https://shoji-labs.github.io/docs/pwrsudo/enable-execute-elevated
  #>
  [CmdletBinding(HelpUri = 'https://shoji-labs.github.io/docs/pwrsudo/enable-execute-elevated')]
  param()

  if (Test-IsUnix) {
    Write-Host "On Unix, native sudo is used. No setup needed."
    return
  }

  if (!(Test-IsAdmin))
  {
    $shell = if ("Core" -eq $PSEdition) { "pwsh" } else { "powershell" }
    Open-Elevated -wait $shell -Ex ByPass -c Enable-Execute-Elevated
    return
  }

  if ($null -eq (Get-Command gsudo -ErrorAction Ignore))
  {
    if ($null -eq (Get-Command scoop -ErrorAction Ignore))
    {
      Invoke-Expression (New-Object System.Net.WebClient).DownloadString('https://get.scoop.sh')
    }
    scoop install gsudo
  }

  gsudo config CacheMode auto
  gsudo config CacheDuration 00:30:00
}

function global:Execute-Elevated
{
  <#
  .SYNOPSIS
    Runs a command elevated in the current console through gsudo. Alias on Windows: sudo.

  .DESCRIPTION
    Everything after the command name is passed to gsudo, so sudo works as it does on macOS and
    Linux, where the alias is not defined and the native sudo runs. Run Enable-Execute-Elevated once
    first.

  .EXAMPLE
    sudo Set-Service sshd -StartupType Automatic

  .LINK
    https://shoji-labs.github.io/docs/pwrsudo/execute-elevated
  #>
  param()
  # No [CmdletBinding()]: the command to run arrives in $args, which an advanced function rejects.
  if ($null -eq (Get-Command gsudo -ErrorAction Ignore))
  {
    Write-Error "gsudo not found, run Enable-Execute-Elevated"
    return
  }
  gsudo $args
}

function global:Enable-SSH
{
  <#
  .SYNOPSIS
    Installs and starts the OpenSSH server on Windows, with a chosen default shell.

  .DESCRIPTION
    Adds the OpenSSH client and server capabilities, starts sshd and ssh-agent automatically,
    opens TCP port 22 in the firewall and sets the shell that SSH sessions get. Run it elevated.

  .PARAMETER shell
    The default shell for SSH sessions. Defaults to Windows PowerShell; pass the path of pwsh.exe
    to get PowerShell 7.

  .LINK
    https://shoji-labs.github.io/docs/pwrsudo/enable-ssh
  #>
  [CmdletBinding(HelpUri = 'https://shoji-labs.github.io/docs/pwrsudo/enable-ssh')]
  param($shell = "C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe")

  Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0
  Add-WindowsCapability -Online -Name OpenSSH.Client~~~~0.0.1.0
  Set-Service -Name sshd -StartupType 'Automatic'
  Set-Service -Name ssh-agent -StartupType 'Automatic'
  New-NetFirewallRule -Name sshd -DisplayName 'OpenSSH Server (sshd)' -Enabled True -Direction Inbound -Protocol TCP -Action Allow -LocalPort 22
  if (!(Test-Path "HKLM:\SOFTWARE\OpenSSH"))
  {
    New-Item "HKLM:\SOFTWARE\OpenSSH" | Out-Null
  }
  New-ItemProperty -Path "HKLM:\SOFTWARE\OpenSSH" -Name DefaultShell -Value $shell -PropertyType String -Force
  Restart-Service ssh-agent
  Restart-Service sshd
}

function global:Add-AdministratorsAuthorizedKeys
{
  <#
  .SYNOPSIS
    Adds a public key to the Windows OpenSSH administrators_authorized_keys file and fixes its permissions.

  .DESCRIPTION
    OpenSSH on Windows reads the keys of Administrators accounts from
    C:\ProgramData\ssh\administrators_authorized_keys and ignores the file unless only
    Administrators and SYSTEM can access it. This appends the key, with a dated comment, and
    resets the file's access list to those two. Run it elevated.

  .PARAMETER newKey
    The public key line to add. Without it, only the permissions are fixed.

  .LINK
    https://shoji-labs.github.io/docs/pwrsudo/add-administratorsauthorizedkeys
  #>
  [CmdletBinding(HelpUri = 'https://shoji-labs.github.io/docs/pwrsudo/add-administratorsauthorizedkeys')]
  param($newKey)

  $serverKeys = "C:\ProgramData\ssh\administrators_authorized_keys"
  if ($null -ne $newKey)
  {
    $when = [datetime]::Now.ToString("y/MM/dd HH:mm:ss")
    Add-Content -Value "# Added by PwrSudo on $when" $serverKeys -Encoding UTF8 -Force
    Add-Content -Value $newKey $serverKeys -Encoding UTF8 -Force
  }
  $acl = Get-Acl $serverKeys
  $acl.SetAccessRuleProtection($true, $false)
  $acl.SetAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule("Administrators","FullControl","Allow")))
  $acl.SetAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule("SYSTEM","FullControl","Allow")))
  $acl | Set-Acl
}

Export-ModuleMember -Function Test-IsUnix, Test-IsAdmin
Export-ModuleMember -Function Open-Elevated, Execute-Elevated, Enable-Execute-Elevated
Export-ModuleMember -Function Enable-SSH, Add-AdministratorsAuthorizedKeys

Set-Alias elevate Open-Elevated -Scope Global
if (!(Test-IsUnix)) {
  Set-Alias sudo Execute-Elevated -Scope Global
}
