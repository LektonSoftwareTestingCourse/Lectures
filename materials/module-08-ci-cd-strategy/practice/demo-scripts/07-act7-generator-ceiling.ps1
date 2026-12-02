# 07-act7-generator-ceiling.ps1 - Акт 7. "Генератор - тоже система" (3 минуты).
#
# Экран: терминал + Terminal-simulator Observability.
# Мысль: у генератора нагрузки свой потолок. Просим 200 TPS - факт не удваивается.
#
# Скрипт делает замер на двух уровнях (100 и 200 TPS) и считает отношение
# "факт / запрошено". Если при удвоении запроса факт почти не растёт -
# упёрлись в потолок генератора, а не в систему.
#
# ОСТОРОЖНО: на 200 TPS rate limiter Gateway (100 токенов на IP) начнёт
# отсекать запросы и вернёт 429. Это спроектированная защита, не дефект.
# Если не хотите этой темы на демо - запускайте с -MaxTps 100.
#
# Запуск: powershell -ExecutionPolicy Bypass -File 07-act7-generator-ceiling.ps1
#         powershell -ExecutionPolicy Bypass -File 07-act7-generator-ceiling.ps1 -MaxTps 100

[CmdletBinding()]
param(
    # По 2000 на точку: на 100 TPS это 20 с, на 200 TPS - 10 с. Окно rate[60s]
    # на панели всё равно размажет, но акт 7 смотрит на ответ ГЕНЕРАТОРА
    # (сколько он реально отправил), а не на панель, поэтому длины хватает.
    [int]$Count = 2000,
    [int]$BaseTps = 100,
    [int]$MaxTps = 200,
    [switch]$OpenDashboard
)

. "$PSScriptRoot\_common.ps1"

Write-Act -Number '7' -Title 'Генератор - тоже система'

if ($OpenDashboard) { Open-Dashboard -Name 'terminal-simulator-observability' }

Assert-Observability

function Measure-CeilingPoint {
    param([int]$Requested)

    Write-Host ''
    Write-Host ("  --- Запрос {0} TPS ---" -f $Requested) -ForegroundColor Cyan
    $run = Invoke-LoadRun -Count $Count -Tps $Requested -Scenario 'normal'

    return [pscustomobject]@{
        Requested   = $Requested
        Actual      = $run.ActualTps
        Ratio       = $run.TpsRatio
        RateLimited = $run.RateLimited
        ElapsedMs   = $run.ElapsedMs
    }
}

$basePoint = Measure-CeilingPoint -Requested $BaseTps
$maxPoint  = Measure-CeilingPoint -Requested $MaxTps

# --- Сводка ------------------------------------------------------------------
Write-Host ''
Write-Host '  Сравнение:' -ForegroundColor Cyan
Write-Host ("    {0,-12} {1,-12} {2,-12} {3}" -f 'Запрошено', 'Факт TPS', 'Факт/запрос', '429') -ForegroundColor Gray
Write-Host ("    {0,-12} {1,-12} {2,-12} {3}" -f "$($basePoint.Requested)", "$($basePoint.Actual)", ("x" + $basePoint.Ratio), "$($basePoint.RateLimited)") -ForegroundColor Gray
Write-Host ("    {0,-12} {1,-12} {2,-12} {3}" -f "$($maxPoint.Requested)", "$($maxPoint.Actual)", ("x" + $maxPoint.Ratio), "$($maxPoint.RateLimited)") -ForegroundColor Gray

$tpsGain = if ($basePoint.Actual -gt 0) {
    [math]::Round($maxPoint.Actual / $basePoint.Actual, 2)
}
else {
    $null
}

Write-Host ''
Write-Metric -Name 'Запрос вырос в' -Value ("x" + [math]::Round($MaxTps / $BaseTps, 1))
Write-Metric -Name 'Факт вырос в'   -Value ("x" + $tpsGain) -Color Cyan

$ceilingHit = ($null -ne $tpsGain -and $tpsGain -lt 1.3)
if ($ceilingHit) {
    Write-Host ''
    Write-Host '  РЕЗУЛЬТАТ: факт почти не вырос при удвоении запроса - упёрлись в потолок генератора.' -ForegroundColor Yellow
}
if ($maxPoint.RateLimited -gt 0) {
    Write-Note "Rate limiter Gateway отсек $($maxPoint.RateLimited) запросов. В .env: TRANSACTIONS_RATE_LIMIT_CAPACITY=100 и REFILL_PER_SECOND=100 - сто токенов на IP."
}

# Реплика строится из фактических чисел: при -MaxTps 100 говорить про
# "двести TPS" было бы неправдой.
$sayCeiling = @"
Финальный акт. Прошу $MaxTps транзакций в секунду. Система даёт $($maxPoint.Actual) -
при $BaseTps давала $($basePoint.Actual). Запрос вырос в $([math]::Round($MaxTps / $BaseTps, 1)) раза,
а факт - только в $tpsGain. Потолок.
Почему - смотрим в код генератора. Внутри главного цикла сабмита стоит
Thread.sleep(1000 / tps). При $MaxTps TPS это sleep на $([math]::Round(1000 / $MaxTps, 1)) миллисекунд.
Но гранулярность системного таймера Windows - пятнадцать с половиной миллисекунд.
Значит sleep(5) и sleep(15) спят примерно одинаково.
"@
Write-Say $sayCeiling

Write-Say @'
Вот главный урок лекции в живом виде: генератор нагрузки - тоже система,
и у него тоже есть потолок. Если бы я не проверил, я бы решил,
что нашёл деградацию СМП. А на самом деле я измерил свой собственный инструмент.
На Linux этот же код дал бы сто TPS.
'@

Write-Host ''
Write-Note 'Студенты на практике 8 наступят на эти же грабли. Если поставить tps=100 и увидеть провал throughput - это дефект стенда, а не системы.'

Add-Journal -Act '07-generator-ceiling' -Data @{
    BaseTps         = $BaseTps
    BaseActualTps   = $basePoint.Actual
    MaxTps          = $MaxTps
    MaxActualTps    = $maxPoint.Actual
    TpsGain         = $tpsGain
    RateLimited     = $maxPoint.RateLimited
    CeilingDetected = $ceilingHit
}

Show-Checkpoint -Hint 'Переключитесь на System Overview. Enter - финал'
