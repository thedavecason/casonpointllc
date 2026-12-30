#CasonPoint eGPU Nvidia Error 43 Fixer: Requires PowerShell as an Administrator, and now the script will tell you
#2026-12-19 (v2) updates: Added support for Error 14 via stop/start, added admin check, added "Unknown" (disconnected) filter
#If you get policy exception 135170 "cannot be loaded because running scripts is disabled on this system." run this first Set-ExecutionPolicy -ExecutionPolicy Bypass -Scope CurrentUser
function Check-IsElevated {
    return ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

if (-not (Check-IsElevated)) {
    Write-Warning "You do not have Administrator rights. Re-run as Administrator."
    $ep = Get-ExecutionPolicy -Scope CurrentUser
    Write-Warning "Execution Policy: $ep"
    break
}

$gpus= Get-PnpDevice -Class "Display" -Status OK,Error
$gpus | Select-Object | Format-Table -Autosize -Wrap
Write-Output "`n"
foreach ($gpu in $gpus) {
    $egpu_inst = $gpu.InstanceId
    $egpu_stat = $gpu.Status
    if($egpu_stat -eq "Error") {
        
        Write-Output "Error found on $gpu"
        $g2f_code = (Get-PnpDeviceProperty -InstanceId $egpu_inst -KeyName DEVPKEY_Device_ProblemCode).Data
        $g2f_driver_key = (Get-PnpDeviceProperty -InstanceId $egpu_inst -KeyName DEVPKEY_Device_Driver).Data
        Write-Output "Error Code: $g2f_code"
        if($g2f_code -eq 10) {Write-Output "Install Nvidia Driver"}
        elseif($g2f_code -eq 12) {Write-Output "Make Driver Memory Space Available with REBAR or Above 4G Decoding or Disable Other Devices"}
        elseif($g2f_code -eq 43) {Write-Output "Applying error 43 fix for Nvidia eGPU"
            Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Class\$($g2f_driver_key)" -Name "RM1774520"  -Value 1 -Type DWord
            $Timeout = 5
            $Elapsed = 0
            $Device=Get-PnpDevice -InstanceId $egpu_inst | Disable-PnpDevice -Confirm:$false
            do {
                Start-Sleep -Seconds 1
                $Device = Get-PnpDevice -InstanceId $DeviceID -ErrorAction Stop
                $Elapsed++
                Write-Output "Elapsed: $($Elapsed) \r\n Timeout: $($Timeout) \r\n DeviceProblem: $($Device.Problem)"
            } until ($Device.Problem -eq 22 -or $Elapsed -ge $Timeout)
            #Get-PnpDevice -InstanceId $egpu_inst | Enable-PnpDevice -Confirm:$false
            $Device | Enable-PnpDevice -Confirm:$false
            Write-Output "Checking results... $($gpu.Name)"
            $dbl_chk = (Get-PnpDeviceProperty -InstanceId $egpu_inst -KeyName DEVPKEY_Device_ProblemCode).Data
            Write-Output "Current error state: $($dbl_chk)"
            if($dbl_chk -eq 43) {Write-Output "Error 43 primary fix failed, attempting secondary error 43 fix for Nvidia eGPU"
                Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Class\$($g2f_driver_key)" -Name "RM1457588"  -Value 1 -Type DWord
                Get-PnpDevice -InstanceId $egpu_inst | Disable-PnpDevice -Confirm:$false
                Get-PnpDevice -InstanceId $egpu_inst | Enable-PnpDevice -Confirm:$false
                Write-Output "Checking secondary fix results... $($gpu.Name)"
            Start-Sleep -Seconds 5
            $dbl_chk = (Get-PnpDeviceProperty -InstanceId $egpu_inst -KeyName DEVPKEY_Device_ProblemCode).Data
            Write-Output "Current error state: $($dbl_chk)"
                }
            #Get-PnpDeviceProperty -InstanceId $egpu_inst
            }
        elseif($g2f_code -eq 14) {Write-Output "Stopping and starting eGPU. If this doesn't work, manually disable the device, restart, then manually re-enable the device."
            Get-PnpDevice -InstanceId $egpu_inst | Disable-PnpDevice -Confirm:$false
            Get-PnpDevice -InstanceId $egpu_inst | Enable-PnpDevice -Confirm:$false
            Get-PnpDeviceProperty -InstanceId $egpu_inst
            }
        }
    else
    {Write-Output "No Error Found on $($gpu)"}
}
    