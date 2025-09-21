# Script to get connected Bluetooth devices and their details
# This will return JSON data about connected Bluetooth devices

# Devices that are BOTH paired AND connected
$pairedDevices = Get-PnpDevice -Class Bluetooth | Where-Object { $_.Status -eq 'OK' }

# Get actively connected devices using the BluetoothDevice interface
$bluetoothDevices = @()
try {
    Add-Type -AssemblyName System.Runtime.WindowsRuntime
    $asTaskGeneric = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
    
    # Get the Bluetooth API
    $bleDevice = [Windows.Devices.Bluetooth.BluetoothAdapter, Windows.System.Devices, ContentType = WindowsRuntime]::GetDefaultAsync()
    $bleDeviceGet = $asTaskGeneric.MakeGenericMethod([Windows.Devices.Bluetooth.BluetoothAdapter]).Invoke($null, @($bleDevice))
    $bleAdapter = $bleDeviceGet.GetAwaiter().GetResult()
    
    if ($bleAdapter) {
        # Get connected devices
        $deviceSelector = [Windows.Devices.Bluetooth.BluetoothDevice, Windows.System.Devices, ContentType = WindowsRuntime]::GetDeviceSelectorFromConnectionStatus([Windows.Devices.Bluetooth.BluetoothConnectionStatus]::Connected)
        $deviceAQS = [Windows.Devices.Enumeration.DeviceInformation, Windows.System.Devices, ContentType = WindowsRuntime]::FindAllAsync($deviceSelector)
        $getDeviceTask = $asTaskGeneric.MakeGenericMethod([Windows.Devices.Enumeration.DeviceInformationCollection]).Invoke($null, @($deviceAQS))
        $devices = $getDeviceTask.GetAwaiter().GetResult()
        
        foreach ($device in $devices) {
            $deviceInfo = [PSCustomObject]@{
                DeviceID = $device.Id
                FriendlyName = $device.Name
                IsActive = $true
            }
            $bluetoothDevices += $deviceInfo
        }
    }
}
catch {
    Write-Output "Error accessing Bluetooth API: $_"
}

# Process paired devices from PnP
$allDevices = @()

# First -> Add PnP devices
$pairedDevices | ForEach-Object {
    $deviceId = $_.InstanceId
    $friendlyName = $_.FriendlyName
    
    $isActive = $false
    foreach ($activeDevice in $bluetoothDevices) {
        if ($activeDevice.FriendlyName -eq $friendlyName) {
            $isActive = $true
            break
        }
    }
    
    $allDevices += [PSCustomObject]@{
        DeviceID = $deviceId
        FriendlyName = $friendlyName
        IsActive = $isActive
    }
}

# Second -> Add any Bluetooth API devices: which weren't already in the PnP list
foreach ($activeDevice in $bluetoothDevices) {
    $exists = $false
    foreach ($device in $allDevices) {
        if ($device.FriendlyName -eq $activeDevice.FriendlyName) {
            $exists = $true
            break
        }
    }
    
    if (-not $exists) {
        $allDevices += $activeDevice
    }
}

$allDevices | ConvertTo-Json