# PwrSudo
Implements Unix/sudo (Execute-Elevated) for powershell

**Documentation:** [shoji-labs.github.io/docs/pwrsudo](https://shoji-labs.github.io/docs/pwrsudo/). `Get-Help <command> -Online` opens a command's page.

![Screenshoot](https://github.com/shoji-labs/PwrSudo/raw/main/PwrSudo.gif)

## Installation

Execute this command on your PowerShell:
```
Install-Module -Name PwrSudo -CurrentUser
Import-Module PwrSudo
```
The first time that the script run, it will prompt the UAC dialog box, this is expected and normal.
