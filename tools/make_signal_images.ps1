# img/008-6.png と 008-7.png (内閣府 交通安全イラスト集) から、アプリで使う信号灯の画像を作る。
# 出力: assets/signals/red.png, green.png, off.png (青点滅の消灯側)
# 加工: 周囲を切り抜き、外側の白を透明にし、off.png は青の人形を消灯時の灰色に塗り替える。
# 実行: pwsh tools/make_signal_images.ps1 (リポジトリの直下で)
Add-Type -AssemblyName System.Drawing
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$out = Join-Path $root 'assets\signals'
New-Item -ItemType Directory -Force $out | Out-Null
$crop = [System.Drawing.Rectangle]::new(70, 10, 147, 267)

function Save-Signal([string]$src, [string]$name, [bool]$turnOff) {
  $full = [System.Drawing.Bitmap]::new((Join-Path $root "img\$src"))
  $b = $full.Clone($crop, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $full.Dispose()
  if ($turnOff) {
    # 下の灯の青 (1,179,187) を、消灯した人形の灰色 (114,113,113) に置き換える。縁は混ざり具合で按分する。
    for ($y = 135; $y -lt $b.Height; $y++) { for ($x = 0; $x -lt $b.Width; $x++) {
      $c = $b.GetPixel($x, $y)
      $t = [Math]::Min(1.0, ($c.G - $c.R) / 178.0)
      if ($t -le 0.1) { continue }
      $mix = { param($bg, $fg) [int][Math]::Round($bg + ($fg - $bg) * $t) }
      $b.SetPixel($x, $y, [System.Drawing.Color]::FromArgb(255, (& $mix 89 114), (& $mix 86 113), (& $mix 86 113)))
    } }
  }
  # 外周につながる白だけを透明にする (筐体の内側は暗い輪郭で囲まれているので塗られない)。
  $seen = New-Object 'bool[,]' $b.Width, $b.Height
  $stack = [System.Collections.Generic.Stack[int[]]]::new()
  for ($x = 0; $x -lt $b.Width; $x++) { $stack.Push(@($x, 0)); $stack.Push(@($x, ($b.Height - 1))) }
  for ($y = 0; $y -lt $b.Height; $y++) { $stack.Push(@(0, $y)); $stack.Push(@(($b.Width - 1), $y)) }
  while ($stack.Count -gt 0) {
    $p = $stack.Pop(); $x = $p[0]; $y = $p[1]
    if ($x -lt 0 -or $y -lt 0 -or $x -ge $b.Width -or $y -ge $b.Height -or $seen[$x, $y]) { continue }
    $seen[$x, $y] = $true
    $c = $b.GetPixel($x, $y)
    if ($c.R -lt 250 -or $c.G -lt 250 -or $c.B -lt 250) { continue }
    $b.SetPixel($x, $y, [System.Drawing.Color]::FromArgb(0, 255, 255, 255))
    $stack.Push(@(($x + 1), $y)); $stack.Push(@(($x - 1), $y)); $stack.Push(@($x, ($y + 1))); $stack.Push(@($x, ($y - 1)))
  }
  $b.Save((Join-Path $out $name), [System.Drawing.Imaging.ImageFormat]::Png)
  $b.Dispose()
}

Save-Signal '008-7.png' 'red.png' $false
Save-Signal '008-6.png' 'green.png' $false
Save-Signal '008-6.png' 'off.png' $true
