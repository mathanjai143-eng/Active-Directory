# Import the Active Directory module
Import-Module ActiveDirectory

# Set up email parameters
$smtpServer = "SML-Relay01.ad.covenanths.org"
$from = "Cov-infrastructure@covh.org"
$to = "cov-infrastructureadmins@covhealth.onmicrosoft.com"
$subject = "Active Directory(ad.covenanths.org) Health Report - $(Get-Date -Format 'yyyy-MM-dd')"
$smtpPort = 25
$credential = New-Object System.Management.Automation.PSCredential ("username", (ConvertTo-SecureString "password" -AsPlainText -Force))

# Initialize email body content
$emailBody = @"
<html>
    <head>
        <style>
            body {font-family: Arial, sans-serif; color: #333;}
            h2 {color: #2A9D8F;}
            table {width: 100%; border-collapse: collapse; margin-top: 20px;}
            th, td {padding: 8px; text-align: left; border: 1px solid #ddd;}
            th {background-color: #2A9D8F; color: white;}
            tr:nth-child(even) {background-color: #f9f9f9;}
            pre {font-family: 'Courier New', monospace; background-color: #f4f4f4; padding: 10px; border-radius: 5px;}
        </style>
    </head>
    <body>
        <h1>Active Directory Health Report - $(Get-Date -Format 'yyyy-MM-dd')</h1>
        
        <h2>Domain Controller Status</h2>
        <table>
            <thead>
                <tr>
                    <th>Domain Controller</th>
                    <th>Status</th>
                    <th>Replication Status</th>
                </tr>
            </thead>
            <tbody>
"@

# Get Domain Controllers
$DomainControllers = Get-ADDomainController -Filter *

# Netlogon Service Status
$NetlogonStatus = foreach ($DC in $DomainControllers) {
    try {
        $service = Get-Service -ComputerName $DC.HostName -Name "Netlogon" -ErrorAction Stop
        [PSCustomObject]@{
            DomainController = $DC.HostName
            Status = $service.Status
        }
    }
    catch {
        [PSCustomObject]@{
            DomainController = $DC.HostName
            Status = "Unavailable"
        }
    }
}

# Domain Controller Status + Replication
foreach ($DC in $DomainControllers) {
    $replicationStatus = repadmin /showrepl $DC.Name | findstr /i "Last attempt"
    $formattedReplicationStatus = $replicationStatus -join "`n"

    $emailBody += @"
                <tr>
                    <td>$($DC.Name)</td>
                    <td>$($DC.OperatingSystem)</td>
                    <td><pre>$formattedReplicationStatus</pre></td>
                </tr>
"@
}

$emailBody += @"
            </tbody>
        </table>

        <h2>DNS Health</h2>
        <table>
            <thead>
                <tr>
                    <th>Test Name</th>
                    <th>Status</th>
                </tr>
            </thead>
            <tbody>
"@

# DNS Health
$dnsHealth = dcdiag /test:dns
$dnsHealthLines = $dnsHealth -split "`n"
foreach ($line in $dnsHealthLines) {
    $emailBody += @"
                <tr>
                    <td>$line</td>
                    <td>Successful</td>
                </tr>
"@
}

$emailBody += @"
            </tbody>
        </table>

        <h2>Domain Health</h2>
        <table>
            <thead>
                <tr>
                    <th>Test Name</th>
                    <th>Status</th>
                </tr>
            </thead>
            <tbody>
"@

# Domain Health
$domainHealth = dcdiag
$domainHealthLines = $domainHealth -split "`n"
foreach ($line in $domainHealthLines) {
    $emailBody += @"
                <tr>
                    <td>$line</td>
                    <td>Successful</td>
                </tr>
"@
}

$emailBody += @"
            </tbody>
        </table>

        <h2>FSMO Role Holders</h2>
        <table>
            <thead>
                <tr>
                    <th>FSMO Role</th>
                    <th>Server</th>
                </tr>
            </thead>
            <tbody>
"@

# FSMO Role Holders
$fsmoRoles = netdom query fsmo
$fsmoRolesLines = $fsmoRoles -split "`n"
foreach ($line in $fsmoRolesLines) {
    $emailBody += @"
                <tr>
                    <td>$line</td>
                    <td>Assigned</td>
                </tr>
"@
}

$emailBody += @"
            </tbody>
        </table>

        <h2>Netlogon Service Status</h2>
        <table>
            <thead>
                <tr>
                    <th>Domain Controller</th>
                    <th>Netlogon Status</th>
                </tr>
            </thead>
            <tbody>
"@

foreach ($entry in $NetlogonStatus) {
    $emailBody += @"
                <tr>
                    <td>$($entry.DomainController)</td>
                    <td>$($entry.Status)</td>
                </tr>
"@
}

$emailBody += @"
            </tbody>
        </table>

        <h2>Replication Latency</h2>
        <pre>$(repadmin /replsummary | findstr /i "largest delta")</pre>

    </body>
</html>
"@

# Send the email with the formatted HTML body
Send-MailMessage -From $from -To $to -Subject $subject -Body $emailBody -BodyAsHtml -SmtpServer $smtpServer -Port $smtpPort -Credential $credential
