$ErrorActionPreference = 'SilentlyContinue'
$port = 8080
$xmrigUrl = 'http://127.0.0.1:18088'
$baseDir = Split-Path -Parent $PSScriptRoot
$configPath = Join-Path $baseDir 'config.json'
$htmlPath = Join-Path $PSScriptRoot 'index.html'
$logPath = Join-Path $baseDir 'xmrig.log'

# Load wallet and API token from ..\config.json when available
$wallet = ''
$xmrigHeaders = @{}
if (Test-Path $configPath) {
    try {
        $cfg = Get-Content -Path $configPath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($cfg.pools -and $cfg.pools.Count -gt 0) {
            $wallet = [string]$cfg.pools[0].user
        }
        if ($cfg.http -and $cfg.http.'access-token') {
            $xmrigHeaders = @{ Authorization = "Bearer $($cfg.http.'access-token')" }
        }
    } catch {}
}

$poolApiUrl = if ($wallet -and $wallet -notlike '*COLE_*') { "https://supportxmr.com/api/miner/$wallet/stats" } else { '' }
$netApiUrl = 'https://supportxmr.com/api/network/stats'
$priceApiUrl = 'https://api.coingecko.com/api/v3/simple/price?ids=monero&vs_currencies=usd,brl'

$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://127.0.0.1:$port/")
$listener.Start()
Write-Host "XMRig Dashboard rodando em http://127.0.0.1:$port/"

$poolCache = @{ ts = [datetime]::MinValue; json = '{"error":"loading"}' }
$marketCache = @{ ts = [datetime]::MinValue; json = '{"error":"loading"}' }

function Send-Response($ctx, [string]$body, [string]$contentType = 'application/json; charset=utf-8', [int]$status = 200) {
    $ctx.Response.KeepAlive = $false
    $ctx.Response.StatusCode = $status
    $ctx.Response.ContentType = $contentType
    $ctx.Response.Headers.Add('Cache-Control', 'no-store')
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($body)
    $ctx.Response.ContentLength64 = $bytes.Length
    $ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length)
    $ctx.Response.OutputStream.Close()
}

function Test-XmrigPort {
    try {
        $tcp = New-Object System.Net.Sockets.TcpClient
        $ar = $tcp.BeginConnect('127.0.0.1', 18088, $null, $null)
        $ok = $ar.AsyncWaitHandle.WaitOne(100, $false)
        if ($ok -and $tcp.Connected) { $tcp.EndConnect($ar); $tcp.Close(); return $true }
        $tcp.Close()
        return $false
    } catch { return $false }
}

while ($listener.IsListening) {
    $ctx = $listener.GetContext()
    $path = $ctx.Request.Url.AbsolutePath

    if ($path -eq '/' -or $path -eq '/index.html') {
        $html = Get-Content -Path $htmlPath -Raw -Encoding UTF8
        Send-Response $ctx $html 'text/html; charset=utf-8'
    }
    elseif ($path -eq '/api/summary') {
        if (-not (Test-XmrigPort)) {
            Send-Response $ctx '{"error":"XMRig API offline"}' 'application/json; charset=utf-8' 502
            continue
        }
        try {
            $summary = Invoke-RestMethod -Uri "$xmrigUrl/2/summary" -Headers $xmrigHeaders -TimeoutSec 2
            $os = Get-CimInstance Win32_OperatingSystem
            $cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
            $totalRamMb = [math]::Round($os.TotalVisibleMemorySize / 1024, 0)
            $freeRamMb = [math]::Round($os.FreePhysicalMemory / 1024, 0)
            $usedRamMb = $totalRamMb - $freeRamMb
            $payload = [PSCustomObject]@{
                xmrig = $summary
                system = @{
                    cpuLoad = $cpu.LoadPercentage
                    totalRamMb = $totalRamMb
                    usedRamMb = $usedRamMb
                    freeRamMb = $freeRamMb
                }
            } | ConvertTo-Json -Depth 8 -Compress
            Send-Response $ctx $payload
        } catch {
            Send-Response $ctx '{"error":"XMRig API offline"}' 'application/json; charset=utf-8' 502
        }
    }
    elseif ($path -eq '/api/backends') {
        if (-not (Test-XmrigPort)) {
            Send-Response $ctx '[]' 'application/json; charset=utf-8' 502
            continue
        }
        try {
            $raw = (Invoke-WebRequest -Uri "$xmrigUrl/2/backends" -Headers $xmrigHeaders -UseBasicParsing -TimeoutSec 2).Content
            Send-Response $ctx $raw
        } catch {
            Send-Response $ctx '[]' 'application/json; charset=utf-8' 502
        }
    }
    elseif ($path -eq '/api/pool') {
        if (-not $poolApiUrl) {
            Send-Response $ctx '{"amtDue":0,"amtPaid":0,"hash":0}'
            continue
        }
        $now = Get-Date
        if (($now - $poolCache.ts).TotalSeconds -ge 30) {
            try {
                $poolCache.json = (Invoke-WebRequest -Uri $poolApiUrl -UseBasicParsing -TimeoutSec 4).Content
                $poolCache.ts = $now
            } catch {
                if ($poolCache.json -eq '{"error":"loading"}') {
                    $poolCache.json = '{"error":"Pool API unavailable"}'
                }
            }
        }
        Send-Response $ctx $poolCache.json
    }
    elseif ($path -eq '/api/market') {
        $now = Get-Date
        if (($now - $marketCache.ts).TotalSeconds -ge 60) {
            try {
                $net = Invoke-RestMethod -Uri $netApiUrl -TimeoutSec 4
                $price = Invoke-RestMethod -Uri $priceApiUrl -TimeoutSec 4
                $marketCache.json = ([PSCustomObject]@{
                    difficulty = $net.difficulty
                    reward = $net.value
                    usd = $price.monero.usd
                    brl = $price.monero.brl
                } | ConvertTo-Json -Compress)
                $marketCache.ts = $now
            } catch {
                if ($marketCache.json -eq '{"error":"loading"}') {
                    $marketCache.json = '{"error":"Market API unavailable"}'
                }
            }
        }
        Send-Response $ctx $marketCache.json
    }
    elseif ($path -eq '/api/logs') {
        if (Test-Path $logPath) {
            $lines = @(Get-Content -Path $logPath -Tail 50 -Encoding UTF8 | ForEach-Object { [string]$_ })
            $json = ([PSCustomObject]@{ lines = $lines } | ConvertTo-Json -Compress)
            Send-Response $ctx $json
        } else {
            Send-Response $ctx '{"lines":[]}'
        }
    }
    elseif ($path -eq '/api/control' -and $ctx.Request.HttpMethod -eq 'POST') {
        try {
            $reader = New-Object System.IO.StreamReader($ctx.Request.InputStream)
            $reqBody = $reader.ReadToEnd() | ConvertFrom-Json
            $method = if ($reqBody.method -eq 'pause') { 'pause' } else { 'resume' }
            $rpcBody = "{`"id`":1,`"jsonrpc`":`"2.0`",`"method`":`"$method`"}"
            $res = Invoke-WebRequest -Uri "$xmrigUrl/json_rpc" -Headers $xmrigHeaders -Method Post -Body $rpcBody -ContentType 'application/json' -UseBasicParsing -TimeoutSec 3
            Send-Response $ctx $res.Content
        } catch {
            Send-Response $ctx '{"error":"Control failed"}' 'application/json; charset=utf-8' 502
        }
    }
    else {
        Send-Response $ctx '{"error":"Not found"}' 'application/json; charset=utf-8' 404
    }
}
