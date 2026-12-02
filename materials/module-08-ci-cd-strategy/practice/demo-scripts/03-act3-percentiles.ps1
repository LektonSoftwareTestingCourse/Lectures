# 03-act3-percentiles.ps1 - Акт 3. "Перцентили" (3 минуты).
#
# Экран: Gateway Observability, панель Latency Percentiles (p50/p95/p99).
# Мысль: среднее врёт, требования фиксируем в перцентилях.
#
# Этот акт - база для сравнения. Запомните p95: в акте 6 он вырастет в разы.
#
# Запуск: powershell -ExecutionPolicy Bypass -File 03-act3-percentiles.ps1

[CmdletBinding()]
param(
    [int]$Count = 500,
    [int]$Tps = 25,
    [switch]$OpenDashboard
)

. "$PSScriptRoot\_common.ps1"

Write-Act -Number '3' -Title 'Перцентили: база 25 TPS'

if ($OpenDashboard) { Open-Dashboard -Name 'gateway-observability' }

Assert-Observability

Write-Do 'База: 500 транзакций на 25 TPS'
$run = Invoke-LoadRun -Count $Count -Tps $Tps -Scenario 'normal'

Write-Host ''
Write-Host '  Перцентили Gateway (окно 60 с):' -ForegroundColor Cyan

$p50 = Get-Percentile -Application 'gateway' -Quantile 0.50
$p95 = Get-Percentile -Application 'gateway' -Quantile 0.95
$p99 = Get-Percentile -Application 'gateway' -Quantile 0.99
$avg = Get-AverageLatency -Application 'gateway'

Write-Metric -Name 'p50 (медиана)' -Value $p50 -Unit ' мс'
Write-Metric -Name 'p95'           -Value $p95 -Unit ' мс' -Color Cyan
Write-Metric -Name 'p99'           -Value $p99 -Unit ' мс'
Write-Metric -Name 'среднее'       -Value $avg -Unit ' мс' -Color DarkGray

Write-Host ''
if ($null -ne $avg -and $null -ne $p95 -and $p95 -gt 0) {
    $ratio = [math]::Round($avg / $p95, 2)
    Write-Note "Среднее / p95 = $ratio. Чем меньше отношение, тем сильнее среднее прячет хвост."
}

Write-Note 'Реплика ниже содержит цифры репетиции (p50 19 мс, p95 44 мс). Если на экране другие значения - называйте вслух те, что видны: смысл акта в соотношении линий, а не в конкретных числах.'

Write-Say @'
Подали двадцать пять транзакций в секунду. Смотрите на три линии.
Нижняя - p50, медиана: типичный пользователь ждёт девятнадцать миллисекунд.
Средняя - p95: сорок четыре миллисекунды. Верхняя - p99: чуть больше.
Система здорова, все метрики в норме.
'@

Write-Say @'
А теперь важное. Если бы я показал вам среднее - оно выглядело бы нормально.
Но среднее скрывает хвост: девяносто девять быстрых запросов и один медленный
дают красивое среднее. Поэтому требования фиксируем в перцентилях:
не "среднее меньше двух секунд", а "p95 меньше двух секунд".
Запомните p95. Сейчас сравним.
'@

Add-Journal -Act '03-percentiles' -Data @{
    RequestedTps = $Tps
    Submitted    = $run.Submitted
    ActualTps    = $run.ActualTps
    P50Ms        = $p50
    P95Ms        = $p95
    P99Ms        = $p99
    AvgMs        = $avg
}

Show-Checkpoint -Hint 'Переключитесь на System Overview (акт 4 - External TPS). Enter - дальше'
