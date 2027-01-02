#CasonPoint eGPU Nvidia Error Fixer (Error43 Fixer+): Requires PowerShell as an Administrator, and now the script will tell you
#If you get policy exception 135170 "cannot be loaded because running scripts is disabled on this system." run this first Set-ExecutionPolicy -ExecutionPolicy Bypass -Scope CurrentUser
#2026-12-31 (v3) updates: Rewrote the restart capabilities as functions that are transition-state aware, formalize constants and functions and reuse code better
#to be completed: Align Error43 registry keys to hardware types vs always trying both in a specific order
#2026-12-19 (v2) updates: Added support for Error 14 via stop/start, added admin check, added "Unknown" (disconnected) filter
#2026-12-19 (v1) Basic registry key write and stop/start of GPU
# For Testing: Remove-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}\0005" -Name "RM1774520" -Force

# CONSTANTS

if (-not (Get-Variable -Name ERR43_STANDARD -ErrorAction SilentlyContinue)) {Set-variable -Name ERR43_STANDARD -Value "RM1774520" -Option Constant}
if (-not (Get-Variable -Name ERR43_ALTERNATE -ErrorAction SilentlyContinue)) {Set-variable -Name ERR43_ALTERNATE -Value "RM1457588" -Option Constant}
if (-not (Get-Variable -Name RESTART_TIMEOUT -ErrorAction SilentlyContinue)) {Set-variable -Name RESTART_TIMEOUT -Value 15 -Option Constant}

# PREREQUISITES

function Check-IsElevated {
    return ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

if (-not (Check-IsElevated)) {
    Write-Warning "You do not have Administrator rights. Re-run as Administrator."
    $ep = Get-ExecutionPolicy -Scope CurrentUser
    Write-Host "Execution Policy: $ep"
    break
}

# FUNCTIONS

function Restart_GPU { 
    Write-Host  "`nRestarting $($gpu_name) Instance $($gpu_inst)`n"
    $try_stop = Stop_Start_GPU -type "Stopp" 
    if ($try_stop) {
    $try_start = Stop_Start_GPU -type "Start" 
    if ($try_start) {Write-Host "Reset succeeded!"        }
        else{Write-Host "Reset failed: An attempt to enable the device did not complete as expected.`nTry manually re-enabling the Display Adapter in Device Manager."}
    }
    else {"Reset failed: An attempt to disable the device did not complete as expected.`nTry manually disbling and re-enabling the Display Adapter in Device Manager."}
}

function Stop_Start_GPU {
    param([string]$type) 
    Write-Host "`n$($type)ing $($gpu_name) Registry Instance $($gpu_reg_position)`n"
    $elapsed = 0
    Write-Host  "$($type)ing GPU ->"
    if ($type -eq "Start") {$gpu | Enable-PnpDevice -Confirm:$false}
    else {$gpu | Disable-PnpDevice -Confirm:$false}
    do {
            Start-Sleep -Seconds 1
            $gpu = Get-PnpDevice -Class "Display" -InstanceId $gpu_inst
            $elapsed++
            $current_pstatus = $gpu.Problem
            Write-Host  "Working..." #" Elapsed: $($elapsed) `n Timeout: $($RESTART_TIMEOUT) `n DeviceProblem: $($gpu_pstatus)"
        } 
    until ($current_pstatus -ne 22 -or $elapsed -ge $RESTART_TIMEOUT)
    if ($gpu_pstatus -eq 22) {
        $result = $false
        Write-Warning "-> GPU not $($type)ed"
    }
    else {
        $result = $true
        Write-Host "-> $($type)ed GPU"
    }
    return $result
}


function Set_Reg_Flag { param([string]$gpu_key,[string]$gpu_flag)
    Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Class\$($gpu_key)" -Name "$($gpu_flag)"  -Value 1 -Type DWord
}

# MAIN
Write-Host "`nCasonPoint Fixer Script Started" -ForegroundColor White -BackgroundColor Blue
$gpus= Get-PnpDevice -Class "Display" -Status OK,Error # Get all active GPU's
$gpus | Select-Object | Format-Table -Autosize -Wrap # List all active GPU's
$prevPref = $ErrorActionPreference
$ErrorActionPreference = 'Stop'

try {
    $gpus= Get-PnpDevice -Class "Display" -Status Error  # Get all busted GPU's
    $gpus_with_errors = $gpus.Count
    Write-Host "Found $($gpus_with_errors) GPU's with errors.`n"
}
catch {
    if ($_.Exception.Message -like "*No matching Win32_PnPEntity objects found*") {
        $gpus = $null
        Write-Host "No Display devices found in an Error state."
    }
    else {
        throw
    }
}
finally {
    $ErrorActionPreference = $prevPref
}

foreach ($gpu in $gpus) {
    $gpu_inst = $gpu.InstanceId
    $gpu_stat = $gpu.Status
    $gpu_name = $gpu.Name    
    $gpu_driver_key = ($gpu | Get-PnpDeviceProperty -KeyName 'DEVPKEY_Device_Driver').Data 
    $gpu_problem = $gpu.Problem
    $gpu_reg_position = $gpu_driver_key.Split('\')[-1]
    Write-Host "Current error state: $($gpu_stat) - $($gpu_problem) - $([int]$gpu_problem)"
    if($gpu_stat -eq "Error") {
        Write-Host "Error Code $($gpu_problem) found on $($gpu)"
        if($gpu_problem -eq 10) {Write-Host "Install Nvidia Driver"}
        elseif($gpu_problem -eq 12) {Write-Host "Make Driver Memory Space Available with REBAR or Above 4G Decoding or Disable Other Devices"}
        elseif($gpu_problem -eq 18) {Write-Host "There is some sort of driver conflict... please try a clean install of the latest driver."}
        elseif($gpu_problem -eq 22) {Write-Host "Device is stopped... Starting now"
            $Start22 = Stop_Start_GPU -type "Start"
        }
        elseif($gpu_problem -eq 43) {Write-Host "Applying error 43 fix for Nvidia eGPU"
            Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Class\$($gpu_driver_key)" -Name $ERR43_STANDARD  -Value 1 -Type DWord
            Restart_GPU 
            Write-Host "Checking results... $($gpu_name)"
            $gpu = Get-PnpDevice -Class "Display" -InstanceId $gpu_inst
            $dbl_chk = $gpu.Problem
            Write-Host "Current error state: $($dbl_chk)"
            if($dbl_chk -eq 43) {Write-Host "Error 43 primary fix failed, attempting secondary error 43 fix for Nvidia eGPU"  -ForegroundColor Yellow
                Remove-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Class\$($gpu_driver_key)" -Name $ERR43_STANDARD -Force
                Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Class\$($gpu_driver_key)" -Name $ERR43_ALTERNATE  -Value 1 -Type DWord
                Restart_GPU 
                Write-Host "Checking secondary fix results... $($gpu_name)"
            $gpu = Get-PnpDevice -Class "Display" -InstanceId $gpu_inst
            $dbl_chk = $gpu.Problem
            Write-Host "Current error state: $($dbl_chk)"
                }
            }
        elseif($gpu_problem -eq 14) {Write-Host "Stopping and starting eGPU. If this doesn't work, manually disable the device, restart, then manually re-enable the device."
            Restart_GPU 
            }
        }
    else {
        Write-Host "No Error Found on $($gpu)"
    }
    $gpu = Get-PnpDevice -Class "Display" -InstanceId $gpu_inst
    $gpu_stat = $gpu.Status
    $gpu_problem = $gpu.Problem
    if ($gpu_problem -eq 0) {
        Write-Host "`nUpdated error state: $($gpu_name) - regkey:$($gpu_reg_position) - $($gpu_stat) - $($gpu_problem) - $([int]$gpu_problem)"
    } else {
        Write-Host "`nUpdated error state is not zero, try the script again: $($gpu_name) - regkey:$($gpu_reg_position) - $($gpu_stat) - $($gpu_problem) - $([int]$gpu_problem)"  -ForegroundColor Yellow
    }
}
Write-Host "`nCasonPoint Fixer Script Complete" -ForegroundColor White -BackgroundColor DarkRed
