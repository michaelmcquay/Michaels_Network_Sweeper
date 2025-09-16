"# ----------------------------- #" 
"# Michael's Network Sweeper v.3 #"
"# ----------------------------- #"
""
# - Create storage for multithreading outputs
$runspaces = [System.Collections.ArrayList]::new()

# - Create storage for active endpoints
$endpoints = [System.Collections.ArrayList]::new()

# - Get Number of Multithreads 
$thread_num = Read-Host "[Enter the Number of Threads]"
if (![int]::TryParse($thread_num, [ref]$null)) { $thread_num = 8 }

Write-Host "THREADS:" $thread_num -ForegroundColor Yellow

# - Create Multithreading pool
$runspacePool = [runspacefactory]::CreateRunspacePool(1, [int]$thread_num)
$runspacePool.Open()

# - Get IP Address
$ip = Read-Host "[Enter the Target IP Address]"
$ip_str_array = $ip -split "\."
$ip_array = $ip_str_array | ForEach-Object { [int]$_ }

# - Get Subnet Address
$subnet = Read-Host "[Enter the Target Subnet Address]"
$subnet_array = $subnet -split "\."

# - Calculate CIDR
$cidr = 0;
foreach ($octet in $subnet_array)
{
    [string]$binary_octet = [Convert]::ToString($octet,2)
    for($i = 0; $i -lt $binary_octet.Length; $cidr += ($binary_octet[$i++] -eq '1')) {}
}

Write-Host "CIDR:" $cidr -ForegroundColor Yellow

# - Calculate Starting Octet
$starting_octet = 0;
$byte_counter = 0;
for ($i = 0; $i -lt $cidr; $i++)
{
    $byte_counter++
    if ($byte_counter -eq 8) 
    { 
        $byte_counter = 0
        $starting_octet++ 
    }
}

Write-Host "Target Octet:" ($starting_octet+1) -ForegroundColor Yellow

# - Query Desired Octet Point
$start_from_zero = $false
$result = Read-Host "[Start from Subnet Zero? (Y/N)]"
if ($result.ToLower() -eq "y") { $start_from_zero = $true }

# - Set Target Octets to Zero
if ($start_from_zero)
{
    if ($starting_octet -le 0) { $ip_array[0] = 0 }
    if ($starting_octet -le 1) { $ip_array[1] = 0 }
    if ($starting_octet -le 2) { $ip_array[2] = 0 }
    if ($starting_octet -le 3) { $ip_array[3] = 0 }
}

# - Parse Through IP Range
while ($true)
{
    # - Increment Last Octet 
    $ip_array[3]++

    # - Carry Last Octet
    for ($i = 3; $i -gt $starting_octet; $i--) {
        if ($ip_array[$i] -ge 256) {
            $ip_array[$i] = 0
            $ip_array[$i - 1]++
        }
    }

    # - Break if Starting Octet is at Max
    if ($ip_array[$starting_octet] -gt 255) { break }

    # - Combine Octets into IP Address
    $temp_ip = ("$($ip_array[0]).$($ip_array[1]).$($ip_array[2]).$($ip_array[3])")

    # - Multithread Snippet
    $ps = [powershell]::Create().AddScript({
        param($address)

        if (Test-Connection ($address) -Count 1) { Write-Output ($address + " Succeeded") }
        
        else { Write-Output ($address + " Failed") }
    })
    
    # - Import Parameters into Snippet
    $ps.AddArgument($temp_ip) | Out-Null

    # - Map Pool & Thread Handle
    $ps.RunspacePool = $runspacePool
    $handle = $ps.BeginInvoke()

    # - Export Thread to Object
     $null = $runspaces.Add([pscustomobject]@{
        Pipe   = $ps
        Handle = $handle
    })

    # - Process Multithreads
    foreach ($r in $runspaces.ToArray()) 
    {
        # - If Thread is Completed
        if ($r.Handle.IsCompleted) 
        {
            $output = $r.Pipe.EndInvoke($r.Handle)
            $endpoints.Add($output) | Out-Null
             
            Write-Host ($output -join "`n")

            $r.Pipe.Dispose()
            $runspaces.Remove($r)
        }
    }
}

# - Process Remaining Multithreads
foreach ($r in $runspaces) {
    $output = $r.Pipe.EndInvoke($r.Handle)
    Write-Host $output
    $endpoints.Add($output) | Out-Null
}

# - Close All Multithreads
$runspacePool.Close()
$runspacePool.Dispose()

# - Filter Endpoints
foreach ($e in $endpoints.ToArray())
{
    if ($e -like "*Succeeded*")
    {
        Write-Host ($e -split ' ')[0]  -ForegroundColor Green
        $endpoints.Remove($e) | Out-Null   
    }
}

# - Get Export Permission
$export_output = $false
$result = Read-Host "[Export Results to File? (Y/N)]"
if ($result.ToLower() -eq "y") { $export_output = $true }

# - Export to File
if ($export_output)
{
    Write-Host "Exporting"
    $endpoints | Out-File -Filepath "./Michaels_Network_Sweeper_Log.txt"
}

# Keep Window Open
Read-Host "[END]"
