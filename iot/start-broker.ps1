param(
    [ValidatePattern('^[a-zA-Z0-9][a-zA-Z0-9_.-]+$')]
    [string]$Container = 'earth-eyes-mqtt',
    [string]$AuthVolume = 'earth-eyes-auth',
    [string]$TlsVolume = 'earth-eyes-tls-v2',
    [ValidatePattern('^[a-zA-Z0-9_.-]+$')]
    [string]$MqttUser = 'earth_eyes',
    [ValidatePattern('^[a-zA-Z0-9.-]+$')]
    [string]$BrokerHost = 'localhost',
    [ValidatePattern('^[0-9.]+$')]
    [string]$BindIp = '127.0.0.1',
    [ValidateRange(1, 65535)]
    [int]$Port = 8883,
    [string]$CaPath = (Join-Path $PSScriptRoot 'ca.crt')
)

$ErrorActionPreference = 'Stop'
$image = 'eclipse-mosquitto:2'

function Invoke-Docker {
    & docker @args
    if ($LASTEXITCODE -ne 0) { throw "Docker a renvoyé le code $LASTEXITCODE." }
}

$names = Invoke-Docker container ls --all --format '{{.Names}}'
if ($names -contains $Container) {
    $running = Invoke-Docker inspect --format '{{.State.Running}}' $Container
    if ($running -ne 'true') { Invoke-Docker start $Container | Out-Host }
    Write-Host 'Conteneur existant réutilisé avec ses paramètres actuels.'
} else {
    $auth = "source=$AuthVolume,target=/auth"
    $tls = "source=$TlsVolume,target=/certs"
    Invoke-Docker volume create $AuthVolume | Out-Null
    Invoke-Docker volume create $TlsVolume | Out-Null

    $hasPasswordFile = Invoke-Docker run --rm --mount "type=volume,$auth,readonly" $image sh -c 'if test -s /auth/passwd; then echo yes; fi'
    if ($hasPasswordFile -ne 'yes') {
        Invoke-Docker run --rm -it --mount "type=volume,$auth" $image mosquitto_passwd -c /auth/passwd $MqttUser | Out-Host
        Invoke-Docker run --rm --mount "type=volume,$auth" $image sh -ec 'chown mosquitto:mosquitto /auth/passwd; chmod 600 /auth/passwd'
    }
    $hasCertificate = Invoke-Docker run --rm --mount "type=volume,$tls,readonly" $image sh -c 'if test -s /certs/ca.crt && test -s /certs/server.crt && test -s /certs/server.key; then echo yes; fi'
    if ($hasCertificate -ne 'yes') {
        $bootstrap = Join-Path $PSScriptRoot 'generate-tls.sh'
        Invoke-Docker run --rm --mount "type=volume,$tls" --mount "type=bind,source=$bootstrap,target=/generate-tls.sh,readonly" $image sh /generate-tls.sh $BrokerHost | Out-Host
    }

    $config = Join-Path $PSScriptRoot 'mqtt-config/mosquitto.conf'
    Invoke-Docker run -d --name $Container --publish "${BindIp}:${Port}:8883" --mount "type=bind,source=$config,target=/mosquitto/config/mosquitto.conf,readonly" --mount "type=volume,$auth,readonly" --mount "type=volume,$tls,readonly" $image | Out-Null
}
$running = Invoke-Docker inspect --format '{{.State.Running}}' $Container
if ($running -ne 'true') {
    throw "Le conteneur $Container est arrêté. Consulter ses journaux Docker."
}
$endpoint = Invoke-Docker port $Container '8883/tcp'
$localCa = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($CaPath)
$caDirectory = Split-Path -Parent $localCa
if (-not (Test-Path -LiteralPath $caDirectory -PathType Container)) {
    throw "Dossier du certificat introuvable : $caDirectory"
}
Invoke-Docker cp "${Container}:/certs/ca.crt" $localCa
Write-Host "MQTT TLS : $endpoint. Certificat public : $localCa"
