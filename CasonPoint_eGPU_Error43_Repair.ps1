#CasonPoint eGPU Nvidia Error 43 Fixer: Requires PowerShell as an Administrator
#If you get policy exception 135170 "cannot be loaded because running scripts is disabled on this system." run this first Set-ExecutionPolicy -ExecutionPolicy Bypass -Scope CurrentUser
$gpus= Get-PnpDevice -Class "Display" 
$gpus | Select-Object | Format-Table -Autosize -Wrap
Write-Output "`n"
foreach ($gpu in $gpus) {
    if($gpu.Status -eq "Error") {
    Write-Output "Error found on $gpu"
    $g2f_code = (Get-PnpDeviceProperty -InstanceId $gpu.InstanceId -KeyName DEVPKEY_Device_ProblemCode).Data
    $g2f_driver_key = (Get-PnpDeviceProperty -InstanceId $gpu.InstanceId -KeyName DEVPKEY_Device_Driver).Data
    Write-Output "Error Code: $g2f_code"
    if($g2f_code -eq 10) {Write-Output "Install Nvidia Driver"}
    elseif($g2f_code -eq 12) {Write-Output "Make Driver Memory Space Available with REBAR or Above 4G Decoding or Disable Other Devices"}
    elseif($g2f_code -eq 43) {Write-Output "Applying error 43 fix for Nvidia eGPU"
        Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Class\$g2f_driver_key" -Name "RM1774520"  -Value 1 -Type DWord
        Get-PnpDevice -InstanceId $gpu.InstanceId | Disable-PnpDevice -Confirm:$false
        Get-PnpDevice -InstanceId $gpu.InstanceId | Enable-PnpDevice -Confirm:$false
        Get-PnpDeviceProperty -InstanceId $gpu.InstanceId
        }
    }
    else
    {Write-Output "No Error Found on $gpu"}
}
    