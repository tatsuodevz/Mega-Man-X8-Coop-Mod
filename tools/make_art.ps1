# Draws the launcher's pictures from one piece of art. Usage: tools\make_art.ps1 <image>
param([Parameter(Mandatory)][string]$art)
Add-Type -AssemblyName System.Drawing
$out=Join-Path (Split-Path $PSScriptRoot) 'launcher\assets'
$src=[Drawing.Bitmap]::FromFile((Resolve-Path $art).Path); $k=$src.Width/1522
$W=1060;$H=680
function New-Pic($w,$h){ $b=New-Object Drawing.Bitmap $w,$h,([Drawing.Imaging.PixelFormat]::Format32bppArgb); $g=[Drawing.Graphics]::FromImage($b); $g.SmoothingMode='AntiAlias'; $g.InterpolationMode='HighQualityBicubic'; $g.PixelOffsetMode='HighQuality'; $b; $g }
function Get-Brush($a,$r,$g,$b){ New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb($a,$r,$g,$b)) }
function Add-Round($g,$brush,$x,$y,$w,$h,$r,$pen){ $p=New-Object Drawing.Drawing2D.GraphicsPath; $d=2*$r; $p.AddArc($x,$y,$d,$d,180,90); $p.AddArc($x+$w-$d,$y,$d,$d,270,90); $p.AddArc($x+$w-$d,$y+$h-$d,$d,$d,0,90); $p.AddArc($x,$y+$h-$d,$d,$d,90,90); $p.CloseFigure(); if($brush){$g.FillPath($brush,$p)}; if($pen){$g.DrawPath($pen,$p)} }
# background: blurred and dark everywhere, sharp art on the left melting into it
$tiny,$g=New-Pic 40 26; $ch=[int]($src.Width*$H/$W); $g.DrawImage($src,(New-Object Drawing.Rectangle 0,0,40,26),0,[int](250*$k),$src.Width,$ch,'Pixel'); $g.Dispose()
$bg,$g=New-Pic $W $H; $ia=New-Object Drawing.Imaging.ImageAttributes; $ia.SetWrapMode('TileFlipXY'); $g.DrawImage($tiny,(New-Object Drawing.Rectangle 0,0,$W,$H),0,0,40,26,'Pixel',$ia); $g.FillRectangle((Get-Brush 192 8 8 26),0,0,$W,$H)
$aw=[int]($H*$src.Width/$src.Height); $left,$lg=New-Pic $aw $H; $lg.DrawImage($src,0,0,$aw,$H); $lg.Dispose()
$fade=90; for($x=$aw-$fade;$x -lt $aw;$x++){ $a=($aw-1-$x)/$fade; for($y=0;$y -lt $H;$y++){ $c=$left.GetPixel($x,$y); $left.SetPixel($x,$y,[Drawing.Color]::FromArgb([int](255*$a),$c)) } }
$g.DrawImage($left,0,0,$aw,$H); $g.Dispose(); $flat=$bg.Clone((New-Object Drawing.Rectangle 0,0,$W,$H),[Drawing.Imaging.PixelFormat]::Format24bppRgb); $flat.Save("$out\bg.png")
$line=New-Object Drawing.Pen ([Drawing.Color]::FromArgb(70,160,190,255)),1
$b,$g=New-Pic 500 68; Add-Round $g (Get-Brush 190 12 16 40) 0.5 0.5 499 67 10 $line; $b.Save("$out\card.png")
foreach($s in @('on',46,196,255,27),@('off',70,82,112,3)){ $b,$g=New-Pic 52 28; Add-Round $g (Get-Brush 255 $s[1] $s[2] $s[3]) 0 0 52 28 13.9; $g.FillEllipse((Get-Brush 255 255 255 255),$s[4],3,22,22); $b.Save("$out\$($s[0]).png") }
$b,$g=New-Pic 119 36; Add-Round $g (Get-Brush 255 46 196 255) 0 0 119 36 8; $b.Save("$out\btn_main.png")
$b,$g=New-Pic 119 36; Add-Round $g (Get-Brush 215 24 30 62) 0.5 0.5 118 35 8 $line; $b.Save("$out\btn.png")
# icon: X's face
$ms=New-Object IO.MemoryStream; $bw=New-Object IO.BinaryWriter $ms; $sizes=256,64,48,32,16; $png=@(); foreach($n in $sizes){ $b,$g=New-Pic $n $n; $g.DrawImage($src,(New-Object Drawing.Rectangle 0,0,$n,$n),[int](610*$k),[int](405*$k),[int](270*$k),[int](270*$k),'Pixel'); $m=New-Object IO.MemoryStream; $b.Save($m,'Png'); $png+=,$m.ToArray() }
$bw.Write([uint16]0);$bw.Write([uint16]1);$bw.Write([uint16]$sizes.Count); $off=6+16*$sizes.Count
for($i=0;$i -lt $sizes.Count;$i++){ $q=[byte]($sizes[$i] -band 255); $bw.Write($q);$bw.Write($q);$bw.Write([uint16]0);$bw.Write([uint16]1);$bw.Write([uint16]32);$bw.Write([uint32]$png[$i].Length);$bw.Write([uint32]$off); $off+=$png[$i].Length }
$png | ForEach-Object { $bw.Write([byte[]]$_) }; [IO.File]::WriteAllBytes("$out\icon.ico",$ms.ToArray())
"art $($src.Width)x$($src.Height)"; $src.Dispose()

