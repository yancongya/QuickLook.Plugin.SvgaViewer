param(
    [string]$BundleBin = '',
    [string]$OutDir = ''
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms
Add-Type -AssemblyName System.Drawing, System.IO.Compression, System.IO.Compression.FileSystem

$repoRoot = Split-Path -Parent $PSScriptRoot
$workspace = Split-Path -Parent $repoRoot
$binDir = Join-Path $repoRoot 'bin\Release'
$assemblyName = 'QuickLook.Plugin.SvgaViewer'
if ($BundleBin) {
    $binDir = (Resolve-Path -LiteralPath $BundleBin).Path
    $assemblyName = 'QuickLook.Plugin.MotionViewer'
}
if ([string]::IsNullOrWhiteSpace($OutDir)) {
    $OutDir = Join-Path $workspace ("scratch\layer-inspector\" + [DateTime]::Now.ToString('yyyyMMdd-HHmmss'))
}
if (-not (Test-Path -LiteralPath $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }
$OutDir = (Resolve-Path -LiteralPath $OutDir).Path
$workDir = Join-Path $OutDir 'fixtures'
New-Item -ItemType Directory -Path $workDir -Force | Out-Null

Write-Host "Inspector test bin: $binDir"
Write-Host "Inspector test out: $OutDir"

$pass = 0
$script:passCount = 0
function Assert-True([bool]$Condition, [string]$Label) {
    if (-not $Condition) { throw "ASSERT FAILED: $Label" }
    $script:passCount++
    Write-Host "PASS $Label"
}
function Assert-Equal($Actual, $Expected, [string]$Label) {
    if ("$Actual" -ne "$Expected") { throw "ASSERT FAILED: $Label (expected '$Expected', got '$Actual')" }
    $script:passCount++
    Write-Host "PASS $Label"
}

foreach ($dll in 'QuickLook.Common', 'Microsoft.Web.WebView2.Core', 'Microsoft.Web.WebView2.Wpf', $assemblyName) {
    [Reflection.Assembly]::LoadFrom((Join-Path $binDir "$dll.dll")) | Out-Null
}

# ---------- fixtures ----------
function New-MagentaPngBase64 {
    $bmp = New-Object System.Drawing.Bitmap 16, 16
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.Clear([System.Drawing.Color]::FromArgb(255, 255, 0, 255))
    $g.Dispose()
    $ms = New-Object System.IO.MemoryStream
    $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    $b64 = [Convert]::ToBase64String($ms.ToArray())
    $ms.Dispose()
    return $b64
}
function New-MissingFixture([string]$SourcePath, [string]$TargetPath) {
    $zip = [System.IO.Compression.ZipFile]::OpenRead($SourcePath)
    try {
        $specEntry = $zip.GetEntry('movie.spec')
        $reader = New-Object System.IO.StreamReader($specEntry.Open(), [Text.Encoding]::UTF8)
        $specText = $reader.ReadToEnd()
        $reader.Close()
        $imgEntry = $zip.GetEntry('dengziqi.png')
        $imgStream = $imgEntry.Open()
        $imgMs = New-Object System.IO.MemoryStream
        $imgStream.CopyTo($imgMs)
        $imgStream.Close()
        $imgBytes = $imgMs.ToArray()
        $imgMs.Dispose()
    } finally {
        $zip.Dispose()
    }
    $spec = $specText | ConvertFrom-Json
    $ghost = $spec.sprites[0] | ConvertTo-Json -Depth 20 | ConvertFrom-Json
    $ghost.imageKey = 'ghost.matte'
    $ghost.matteKey = ''
    $spec.sprites = @($spec.sprites) + @($ghost)
    $newSpec = $spec | ConvertTo-Json -Depth 20 -Compress
    if (Test-Path -LiteralPath $TargetPath) { Remove-Item -LiteralPath $TargetPath -Force }
    $outZip = [System.IO.Compression.ZipFile]::Open($TargetPath, [System.IO.Compression.ZipArchiveMode]::Create)
    try {
        $e1 = $outZip.CreateEntry('dengziqi.png')
        $s1 = $e1.Open(); $s1.Write($imgBytes, 0, $imgBytes.Length); $s1.Close()
        $e2 = $outZip.CreateEntry('movie.spec')
        $s2 = $e2.Open()
        $bytes = [Text.Encoding]::UTF8.GetBytes($newSpec)
        $s2.Write($bytes, 0, $bytes.Length)
        $s2.Close()
    } finally {
        $outZip.Dispose()
    }
}
$samples = Join-Path $repoRoot 'Samples'
$rosePath = Join-Path $workDir 'rose-work.svga'
Copy-Item -LiteralPath (Join-Path $samples 'rose.svga') -Destination $rosePath -Force
$mattePath = Join-Path $samples 'matteBitmap_1.x.svga'
$twitterPath = Join-Path $samples 'TwitterHeart.svga'
$missingPath = Join-Path $workDir 'missing-resource.svga'
New-MissingFixture -SourcePath $mattePath -TargetPath $missingPath
$audioFixtureBase64 = 'eJzjYjXSM9AzEOLjZWA44SQKIiREFLi0+LiYk9JzBRgkuBQYNL4wAwB5DQaW'
$magentaBase64 = New-MagentaPngBase64

function Read-Base64([string]$Path) { return [Convert]::ToBase64String([IO.File]::ReadAllBytes($Path)) }

# ---------- panel harness ----------
$script:wv = $null
$script:win = $null
$script:plugin = $null

function Wait-Motion([scriptblock]$Condition, [int]$TimeoutSec = 20) {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    while (-not (& $Condition)) {
        if ($timer.Elapsed.TotalSeconds -gt $TimeoutSec) { throw "Timeout waiting for condition" }
        [Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 25
    }
}
function Invoke-Js([string]$Js) {
    $pending = $script:wv.CoreWebView2.ExecuteScriptAsync($Js)
    Wait-Motion { $pending.IsCompleted }
    return $pending.Result
}
function JsBool([string]$Expr) { return ((Invoke-Js $Expr) -eq 'true') }
function JsVal([string]$Expr) {
    $raw = Invoke-Js $Expr
    if ($raw -eq 'null' -or $raw -eq 'undefined') { return $null }
    return ($raw | ConvertFrom-Json)
}

$helperJs = @'
(() => {
  window.__ti = {
    rows: () => Array.from(document.querySelectorAll('#structBody .s-row[data-row-id]')),
    row: id => document.querySelector('#structBody .s-row[data-row-id="' + id + '"]'),
    rowByName: name => window.__ti.rows().find(r => {
      const n = r.querySelector('.s-name-text') || r.querySelector('.s-name');
      return n && n.textContent === name;
    }),
    body: () => document.getElementById('structBody'),
    stats: () => window.__miStats ? window.__miStats() : null,
    hashCanvas: c => {
      const d = c.getContext('2d').getImageData(0, 0, c.width, c.height).data;
      let h = 2166136261 >>> 0, transparent = 0, opaque = 0, visible = 0;
      for (let i = 0; i < d.length; i += 4) {
        h ^= d[i]; h = Math.imul(h, 16777619) >>> 0;
        h ^= d[i + 1]; h = Math.imul(h, 16777619) >>> 0;
        h ^= d[i + 2]; h = Math.imul(h, 16777619) >>> 0;
        h ^= d[i + 3]; h = Math.imul(h, 16777619) >>> 0;
        if (d[i + 3] === 0) transparent++;
        else { visible++; if (d[i + 3] === 255) opaque++; }
      }
      return { hash: h.toString(16), transparent, opaque, visible, w: c.width, h: c.height };
    },
    thumb: id => {
      const r = window.__ti.row(id);
      const c = r && r.querySelector('.s-thumb canvas');
      return c ? window.__ti.hashCanvas(c) : null;
    },
    canvasHash: c => c ? window.__ti.hashCanvas(c) : null,
    pixel: (canvas, fx, fy) => {
      const x = Math.max(0, Math.min(canvas.width - 1, Math.floor((canvas.width - 1) * fx)));
      const y = Math.max(0, Math.min(canvas.height - 1, Math.floor((canvas.height - 1) * fy)));
      return Array.from(canvas.getContext('2d').getImageData(x, y, 1, 1).data);
    },
    footerPixel: () => {
      const c = document.querySelector('#structFooter .mi-preview-canvas');
      return c ? window.__ti.pixel(c, 0.5, 0.5) : null;
    },
    popoverPixel: () => {
      const c = document.querySelector('#miPopover .mi-popover-canvas');
      return c ? window.__ti.pixel(c, 0.5, 0.5) : null;
    },
    readyThumbs: () => {
      const out = [];
      for (const r of window.__ti.rows()) {
        const slot = r.querySelector('.s-thumb');
        if (!slot || slot.dataset.state !== 'ready') continue;
        const c = slot.querySelector('canvas');
        out.push({
          id: r.dataset.rowId, resourceId: r.dataset.resourceId || '',
          state: 'ready', thumb: c ? window.__ti.hashCanvas(c) : null
        });
      }
      return out;
    },
    visibleThumbs: () => {
      const br = window.__ti.body().getBoundingClientRect();
      const out = [];
      for (const r of window.__ti.rows()) {
        const rr = r.getBoundingClientRect();
        if (rr.bottom < br.top || rr.top > br.bottom) continue;
        const slot = r.querySelector('.s-thumb');
        const c = slot && slot.querySelector('canvas');
        out.push({
          id: r.dataset.rowId, resourceId: r.dataset.resourceId || '',
          state: slot ? slot.dataset.state : '', thumb: c ? window.__ti.hashCanvas(c) : null
        });
      }
      return out;
    },
    mouse: (target, type, x, y, extra) => {
      const init = Object.assign({ bubbles: true, cancelable: true, button: 0, clientX: x || 0, clientY: y || 0 }, extra || {});
      target.dispatchEvent(new MouseEvent(type, init));
    },
    hoverRow: id => {
      const r = window.__ti.row(id);
      if (!r) return false;
      r.dispatchEvent(new MouseEvent('mouseover', { bubbles: true }));
      return true;
    },
    unhoverRow: id => {
      const r = window.__ti.row(id);
      if (!r) return false;
      r.dispatchEvent(new MouseEvent('mouseout', { bubbles: true, relatedTarget: document.body }));
      return true;
    }
  };
  return 'ok';
})()
'@

$injectHelpers = {
    Wait-Motion { $script:wv.CoreWebView2 -and (Invoke-Js "!!window.MotionInspector && !!window.__miStats && document.querySelectorAll('#structBody .s-row[data-row-id]').length > 0 && document.getElementById('status').style.display === 'none'") -eq 'true' } 25
    $r = Invoke-Js $helperJs
    if ($r -ne '"ok"') { throw "Helper inject failed: $r" }
}

function Open-Panel([string]$SamplePath) {
    $script:plugin = New-Object "$assemblyName.Plugin"
    if ($script:plugin.PSObject.Methods['Init']) { $script:plugin.Init() }
    $ctx = New-Object QuickLook.Common.Plugin.ContextObject
    if (-not $script:plugin.CanHandle($SamplePath)) { throw "CanHandle false: $SamplePath" }
    $script:plugin.Prepare($SamplePath, $ctx)
    $script:plugin.View($SamplePath, $ctx)
    $panel = $ctx.ViewerContent
    $script:wv = $panel.FindName('WebView')
    $script:win = New-Object System.Windows.Window
    $script:win.Width = 1000
    $script:win.Height = 700
    $script:win.ShowInTaskbar = $false
    $script:win.Left = -3000
    $script:win.Top = -100
    $script:win.ShowActivated = $false
    $script:win.Content = $panel
    $script:win.Show()
    & $injectHelpers
}
function Close-Panel {
    if ($script:win) { $script:win.Close(); $script:win = $null }
    if ($script:plugin) { $script:plugin.Cleanup(); $script:plugin = $null }
    $script:wv = $null
}
function Save-Shot([string]$Name) {
    $path = Join-Path $OutDir $Name
    $fs = [IO.File]::Open($path, [IO.FileMode]::Create, [IO.FileAccess]::Write, [IO.FileShare]::ReadWrite)
    try {
        $task = $script:wv.CoreWebView2.CapturePreviewAsync([Microsoft.Web.WebView2.Core.CoreWebView2CapturePreviewImageFormat]::Png, $fs)
        Wait-Motion { $task.IsCompleted } 15
        if ($task.IsFaulted) { throw "Capture failed: $Name" }
    } finally { $fs.Dispose() }
    Write-Host "SHOT $path"
}
function Send-LoadBase64([string]$Base64, [int]$Size) {
    $js = "window.postMessage({type:'loadFile', base64:'" + $Base64 + "', fileSize:" + $Size + "}, '*'); 'sent'"
    $r = Invoke-Js $js
    if ($r -ne '"sent"') { throw "Send-LoadBase64 failed: $r" }
    Start-Sleep -Milliseconds 40
    [Windows.Forms.Application]::DoEvents()
}
function Wait-Rows([int]$Count, [string]$FirstName = '', [int]$TimeoutSec = 25) {
    $cond = "document.getElementById('status').style.display === 'none' && document.querySelectorAll('#structBody .s-row[data-row-id]').length === $Count"
    if ($FirstName) {
        $cond = $cond + " && (function(){const n=document.querySelector('#structBody .s-row .s-name-text');return !!n && n.textContent===" + (ConvertTo-Json $FirstName) + ";})()"
    }
    Wait-Motion { (Invoke-Js $cond) -eq 'true' } $TimeoutSec
}

$origCulture = [Threading.Thread]::CurrentThread.CurrentUICulture
$origTemp = $env:TEMP
$origTmp = $env:TMP
$tempSettings = Join-Path ([IO.Path]::GetTempPath()) ("mi-inspector-" + [Guid]::NewGuid().ToString('N').Substring(0, 8))
$env:MOTIONVIEWER_SETTINGS_ROOT = $tempSettings
New-Item -ItemType Directory -Path $tempSettings -Force | Out-Null

$exitCode = 0
try {
    [Threading.Thread]::CurrentThread.CurrentUICulture = [Globalization.CultureInfo]::GetCultureInfo('zh-CN')
    [Threading.Thread]::CurrentThread.CurrentCulture = [Globalization.CultureInfo]::GetCultureInfo('zh-CN')
    Open-Panel $rosePath

    # ---- 1. initial state: lazy thumbnails only when panel opens ----
    $stats0 = JsVal "window.__ti.stats()"
    Assert-Equal $stats0.loads 0 'rose: thumbnails are not loaded while panel is closed'
    Assert-True ((JsBool "document.querySelectorAll('#structBody .s-row[data-row-id]').length === 214")) 'rose: 214 structure rows built'

    Invoke-Js "document.getElementById('btnStruct').click(); 'ok'" | Out-Null
    Wait-Motion { (Invoke-Js "document.getElementById('structPanel').classList.contains('show')") -eq 'true' } 5
    Wait-Motion { (Invoke-Js "window.__miStats().ready >= 4 && window.__miStats().pending === 0 && window.__miStats().running === 0") -eq 'true' } 15
    $statsOpen = JsVal "window.__ti.stats()"
    Assert-True ($statsOpen.loads -ge 4) 'rose: visible thumbnails loaded after panel opens'
    Assert-True ($statsOpen.loads -lt 214) 'rose: thumbnails loaded lazily (far fewer loads than rows)'

    $vis = JsVal "window.__ti.visibleThumbs()"
    $readyThumbs = @($vis | Where-Object { $_.state -eq 'ready' -and $_.thumb })
    Assert-True ($readyThumbs.Count -ge 4) 'rose: visible rows show ready thumbnails'
    # The inspector tabs occupy vertical space, so fewer rows are visible at once.
    # Scroll down a little to load more rows lazily, then return to the top.
    Invoke-Js "window.__ti.body().scrollTop = 220; 'ok'" | Out-Null
    Wait-Motion { (Invoke-Js "(function(){const ids=new Set(window.__ti.readyThumbs().map(t=>t.resourceId));return ids.size >= 3 && window.__miStats().pending === 0 && window.__miStats().running === 0;})()") -eq 'true' } 12
    Invoke-Js "window.__ti.body().scrollTop = 0; 'ok'" | Out-Null
    Wait-Motion { (Invoke-Js "(function(){return window.__ti.visibleThumbs().filter(t=>t.state==='ready'&&t.thumb).length >= 4;})()") -eq 'true' } 8
    $readyThumbs = @(JsVal "window.__ti.readyThumbs()" | Where-Object { $_.state -eq 'ready' -and $_.thumb })
    $byRes = @{}
    foreach ($t in $readyThumbs) {
        if (-not $byRes.ContainsKey($t.resourceId)) { $byRes[$t.resourceId] = @() }
        $byRes[$t.resourceId] += $t.thumb.hash
    }
    $uniqueRes = @($byRes.Keys)
    Assert-True ($uniqueRes.Count -ge 3) 'rose: multiple distinct resources loaded'
    $uniqueHashes = @($readyThumbs | ForEach-Object { $_.thumb.hash } | Select-Object -Unique)
    Assert-True ($uniqueHashes.Count -ge 3) 'rose: different resources render different pixels'
    $shared = @($byRes.Keys | Where-Object { $byRes[$_].Count -gt 1 -and @($byRes[$_] | Select-Object -Unique).Count -eq 1 })
    Assert-True ($shared.Count -ge 1) 'rose: shared resource instances render identical thumbnails'
    $transparentRes = @($readyThumbs | Where-Object { $_.thumb.transparent -gt 0 -and $_.thumb.visible -gt 0 })
    Assert-True ($transparentRes.Count -ge 1) 'rose: at least one thumbnail has transparent pixels over visible content'
    $checker = JsVal "getComputedStyle(document.querySelector('#structBody .s-row .s-thumb[data-state=ready]')).backgroundImage"
    Assert-True ("$checker" -match 'gradient') 'rose: transparent thumbnail uses checkerboard backing'
    $sharedResId = $shared[0]
    $sharedIds = @($readyThumbs | Where-Object { $_.resourceId -eq $sharedResId } | ForEach-Object { $_.id })
    Assert-True ($sharedIds.Count -ge 2) 'rose: shared resource used by multiple visible rows'
    Save-Shot 'rose-zh-open.png'

    # ---- 2. single click pins preview without rebuilding rows / losing scroll ----
    $clickScript = @'
(() => {
  const body = window.__ti.body();
  body.scrollTop = 90;
  const rows = window.__ti.rows();
  const br = body.getBoundingClientRect();
  let pick = null;
  for (const r of rows) {
    const rr = r.getBoundingClientRect();
    if (rr.top >= br.top + 2 && rr.bottom <= br.bottom - 2 && r.dataset.miThumb === 'ready') { pick = r; break; }
  }
  if (!pick) return { error: 'no visible ready row' };
  pick.__mark = 'kept';
  const beforeScroll = body.scrollTop;
  const id = pick.dataset.rowId;
  const name = pick.querySelector('.s-name-text').textContent;
  pick.click();
  const after = window.__ti.row(id);
  return {
    id, name, beforeScroll, afterScroll: body.scrollTop,
    sameNode: after === pick, mark: after && after.__mark,
    selectedCount: document.querySelectorAll('#structBody .s-row.selected').length,
    selectedId: window.__ti.stats().selectedId,
    footerText: document.getElementById('structFooter').innerText
  };
})()
'@
    $clickResult = JsVal $clickScript
    Assert-True ($clickResult.sameNode -eq $true) 'single click: row DOM is not rebuilt'
    Assert-Equal $clickResult.mark 'kept' 'single click: original row node stays connected'
    Assert-Equal $clickResult.afterScroll $clickResult.beforeScroll 'single click: scroll position is preserved'
    Assert-Equal $clickResult.selectedCount 1 'single click: exactly one selected row'
    Assert-Equal $clickResult.selectedId $clickResult.id 'single click: selection id stored'
    Wait-Motion { (Invoke-Js "document.querySelector('#structFooter .mi-preview-media')?.dataset.state === 'ready'") -eq 'true' } 8
    $clickFooter = [string](JsVal "document.getElementById('structFooter').innerText")
    Assert-True ($clickFooter -match '原始素材') 'single click: footer preview labels the original asset'
    Assert-True ($clickFooter -match [regex]::Escape($clickResult.name)) 'single click: footer shows row name'
    $footerPix = JsVal "window.__ti.footerPixel()"
    Assert-True (@($footerPix | Where-Object { $_ -ne $null }).Count -eq 4) 'single click: footer canvas rendered pixels'
    Save-Shot 'rose-zh-selected.png'

    # ---- 3. keyboard focus / arrows ----
    $kbdScript = @'
(() => {
  const rows = window.__ti.rows();
  const a = rows[1], b = rows[2];
  a.focus();
  // Offscreen WPF windows do not deliver native focusin events; synthesize the event
  // that Chromium fires when the real QuickLook window receives focus.
  a.dispatchEvent(new FocusEvent('focusin', { bubbles: true }));
  const first = window.__ti.stats().selectedId;
  const nameA = a.querySelector('.s-name-text').textContent;
  a.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowDown', bubbles: true, cancelable: true }));
  const focusedIsB = document.activeElement === b;
  if (focusedIsB) b.dispatchEvent(new FocusEvent('focusin', { bubbles: true }));
  const second = window.__ti.stats().selectedId;
  const nameB = b.querySelector('.s-name-text').textContent;
  return { first, expectedFirst: a.dataset.rowId, nameA, focusedIsB, second, expectedSecond: b.dataset.rowId, nameB };
})()
'@
    $kbd = JsVal $kbdScript
    Assert-Equal $kbd.first $kbd.expectedFirst 'keyboard: focusing a row previews it'
    Assert-True ($kbd.focusedIsB -eq $true) 'keyboard: ArrowDown moves focus to next row'
    Assert-Equal $kbd.second $kbd.expectedSecond 'keyboard: ArrowDown selection follows focus'
    Wait-Motion { (Invoke-Js "document.querySelector('#structFooter .mi-preview-media')?.dataset.state === 'ready'") -eq 'true' } 8
    $kbdFooter = [string](JsVal "document.getElementById('structFooter').innerText")
    Assert-True ($kbdFooter -match [regex]::Escape($kbd.nameB)) 'keyboard: footer follows focused row'

    # ---- 4. hover: delay, no selection/playback change, cancel paths ----
    $selectedBeforeHover = (JsVal "window.__ti.stats().selectedId")
    $timeBefore = [string](JsVal "document.getElementById('time').textContent")
    Invoke-Js "document.getElementById('structBody').scrollTop = 0; 'ok'" | Out-Null
    Start-Sleep -Milliseconds 80
    [Windows.Forms.Application]::DoEvents()
    $hoverTarget = 'sp_0'
    $hoverName = (JsVal "window.__ti.row('$hoverTarget').querySelector('.s-name-text').textContent")
    Invoke-Js "window.__ti.unhoverRow('$selectedBeforeHover'); window.__ti.hoverRow('$hoverTarget'); 'ok'" | Out-Null
    Start-Sleep -Milliseconds 120
    [Windows.Forms.Application]::DoEvents()
    Assert-True (-not (JsBool "document.getElementById('miPopover')?.classList.contains('show') === true")) 'hover: popover waits ~300ms'
    Wait-Motion { (Invoke-Js "document.getElementById('miPopover')?.classList.contains('show') === true && document.querySelector('#miPopover .mi-popover-media').dataset.state === 'ready'") -eq 'true' } 5
    $pop = JsVal "({name: document.querySelector('#miPopover .mi-popover-name').textContent, meta: document.querySelector('#miPopover .mi-popover-meta').textContent, note: document.querySelector('#miPopover .mi-popover-note').textContent, text: document.getElementById('miPopover').innerText})"
    Assert-True ($pop.name -match [regex]::Escape($hoverName)) 'hover: popover shows hovered layer name'
    Assert-True ($pop.meta -match '\d+ × \d+') 'hover: popover shows natural dimensions'
    Assert-True ($pop.text -match '原始素材') 'hover: popover labels the original asset'
    Assert-Equal (JsVal "window.__ti.stats().selectedId") $selectedBeforeHover 'hover: selection unchanged'
    $timeAfter = [string](JsVal "document.getElementById('time').textContent")
    Assert-True ($timeAfter -ne $timeBefore) 'hover: playback continues while hovering'
    $statsHover = JsVal "window.__ti.stats()"
    Assert-True ($statsHover.popoverVisible -eq $true) 'hover: popover marked visible in stats'
    $popPixels = JsVal "window.__ti.canvasHash(document.querySelector('#miPopover .mi-popover-canvas'))"
    Assert-True ($popPixels.visible -gt 0) 'hover: popover canvas contains opaque pixels'
    Start-Sleep -Milliseconds 180
    [Windows.Forms.Application]::DoEvents()
    Save-Shot 'rose-zh-hover.png'

    # quick pass cancels timer
    $other = $sharedIds[1]
    Invoke-Js "window.__ti.unhoverRow('$hoverTarget'); window.__ti.hoverRow('$other'); 'ok'" | Out-Null
    Start-Sleep -Milliseconds 60
    [Windows.Forms.Application]::DoEvents()
    Invoke-Js "window.__ti.unhoverRow('$other'); 'ok'" | Out-Null
    Start-Sleep -Milliseconds 420
    [Windows.Forms.Application]::DoEvents()
    Assert-True (-not (JsBool "document.getElementById('miPopover').classList.contains('show')")) 'hover: quick pass cancels pending preview'
    Assert-Equal (JsVal "window.__ti.stats().hoverId") '' 'hover: quick pass clears hover state'

    # scroll cancels active popover
    Invoke-Js "window.__ti.hoverRow('$hoverTarget'); 'ok'" | Out-Null
    Wait-Motion { (JsVal "document.getElementById('miPopover').classList.contains('show')") -eq $true } 4
    Invoke-Js "window.__ti.body().scrollTop = window.__ti.body().scrollTop + 36; 'ok'" | Out-Null
    Start-Sleep -Milliseconds 120
    [Windows.Forms.Application]::DoEvents()
    Assert-True (-not (JsBool "document.getElementById('miPopover').classList.contains('show')")) 'hover: scrolling cancels popover'
    Invoke-Js "window.__ti.body().scrollTop = 0; 0" | Out-Null

    # ---- 5. canvas drag + zoom unaffected by inspector ----
    $dragScript = @'
(() => {
  const canvas = document.getElementById('canvas');
  const before = canvas.style.transform;
  window.__ti.mouse(canvas, 'mousedown', 300, 300);
  window.__ti.mouse(document, 'mousemove', 350, 325);
  window.__ti.mouse(document, 'mouseup', 350, 325);
  const moved = canvas.style.transform;
  window.__ti.mouse(canvas, 'dblclick', 350, 325);
  const reset = canvas.style.transform;
  return { before, moved, reset };
})()
'@
    $drag = JsVal $dragScript
    Assert-True ($drag.moved -match 'translate\(50px, ?25px\)') 'canvas: drag still pans the preview with panel open'
    Assert-True ($drag.reset -match 'translate\(0px, ?0px\)' -and $drag.reset -match 'scale\(1\)') 'canvas: double click still resets pan'
    Invoke-Js "document.dispatchEvent(new MouseEvent('mousemove', {bubbles:true})); 'ok'" | Out-Null

    # ---- 6. single frame export still works ----
    $beforePng = @(Get-ChildItem -LiteralPath $workDir -Filter 'rose-work_*.png' -ErrorAction SilentlyContinue)
    Invoke-Js "document.getElementById('btnSave').click(); 'ok'" | Out-Null
    $exportTimer = [Diagnostics.Stopwatch]::StartNew()
    while (@(Get-ChildItem -LiteralPath $workDir -Filter 'rose-work_*.png' -ErrorAction SilentlyContinue).Count -le $beforePng.Count) {
        [Windows.Forms.Application]::DoEvents()
        if ($exportTimer.Elapsed.TotalSeconds -gt 6) { throw 'Single frame export did not produce a PNG' }
        Start-Sleep -Milliseconds 50
    }
    $newPng = @(Get-ChildItem -LiteralPath $workDir -Filter 'rose-work_*.png') | Sort-Object LastWriteTime | Select-Object -Last 1
    $pngBytes = [IO.File]::ReadAllBytes($newPng.FullName)
    $pngW = ([int]$pngBytes[16] -shl 24) -bor ([int]$pngBytes[17] -shl 16) -bor ([int]$pngBytes[18] -shl 8) -bor [int]$pngBytes[19]
    $pngH = ([int]$pngBytes[20] -shl 24) -bor ([int]$pngBytes[21] -shl 16) -bor ([int]$pngBytes[22] -shl 8) -bor [int]$pngBytes[23]
    Assert-True ($pngBytes.Length -gt 1000 -and $pngBytes[0] -eq 0x89 -and $pngBytes[1] -eq 0x50) 'export: single frame PNG written'
    Assert-Equal "$pngW`x$pngH" '750x750' 'export: PNG size matches canvas, not inspector overlay'

    # ---- 7. double-click edit + replace image refreshes preview/cache ----
    $editScript = @'
(() => {
  const r = window.__ti.row('sp_0');
  window.__ti.mouse(r, 'click', 5, 5);
  window.__ti.mouse(r, 'click', 5, 5);
  window.__ti.mouse(r, 'dblclick', 5, 5);
  const edit = document.querySelector('#structBody .s-inline-edit');
  return { edit: !!edit, editId: edit ? edit.dataset.editId : '', selected: window.__ti.stats().selectedId };
})()
'@
    $edit = JsVal $editScript
    Assert-True ($edit.edit -eq $true) 'double-click: inline edit opens after click handlers changed'
    Assert-Equal $edit.editId 'sp_0' 'double-click: inline edit belongs to the activated row'
    Assert-Equal $edit.selected 'sp_0' 'double-click: row remains selected'
    Start-Sleep -Milliseconds 60
    [Windows.Forms.Application]::DoEvents()
    $origThumb = JsVal "window.__ti.thumb('sp_0')"
    $loadsBeforeReplace = (JsVal "window.__ti.stats().loads")
    $replaceScript = @"
(() => {
  const input = document.getElementById('svgaImgInput');
  if (!input) return 'no-input';
  const bin = atob('$magentaBase64');
  const arr = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) arr[i] = bin.charCodeAt(i);
  const file = new File([arr], 'replace.png', { type: 'image/png' });
  const dt = new DataTransfer();
  dt.items.add(file);
  input.files = dt.files;
  input.dispatchEvent(new Event('change', { bubbles: true }));
  return 'sent';
})()
"@
    Assert-Equal (JsVal $replaceScript) 'sent' 'replace: file input change dispatched'
    Wait-Motion { (Invoke-Js "(function(){const t=window.__ti.thumb('sp_0');return !!t && t.hash !== '$($origThumb.hash)';})()") -eq 'true' } 8
    $newThumb = JsVal "window.__ti.thumb('sp_0')"
    Assert-True ($newThumb.hash -ne $origThumb.hash) 'replace: thumbnail refreshed after setImage'
    Wait-Motion { (Invoke-Js "window.__ti.footerPixel() && window.__ti.footerPixel()[0] > 240 && window.__ti.footerPixel()[1] < 20 && window.__ti.footerPixel()[2] > 240") -eq 'true' } 8
    $fpix = JsVal "window.__ti.footerPixel()"
    Assert-True ($fpix[0] -gt 240 -and $fpix[1] -lt 20 -and $fpix[2] -gt 240) 'replace: pinned footer preview shows replaced pixels'
    $loadsAfterReplace = (JsVal "window.__ti.stats().loads")
    Assert-True ($loadsAfterReplace -ge $loadsBeforeReplace + 1) 'replace: cache entry invalidated and reloaded'
    Save-Shot 'rose-zh-replaced.png'
    # hover after replace shows new pixels too
    Invoke-Js "window.__ti.hoverRow('sp_0'); 'ok'" | Out-Null
    Wait-Motion { (Invoke-Js "document.querySelector('#miPopover .mi-popover-media')?.dataset.state === 'ready' && document.getElementById('miPopover').classList.contains('show')") -eq 'true' } 5
    Wait-Motion { (Invoke-Js "window.__ti.popoverPixel() && window.__ti.popoverPixel()[0] > 240 && window.__ti.popoverPixel()[2] > 240") -eq 'true' } 5
    Assert-True ($true) 'replace: hover popover refreshed to replaced pixels'
    Invoke-Js "window.__ti.unhoverRow('sp_0'); 'ok'" | Out-Null

    # all rows referencing resource 11 refresh (image row lives in the images section)
    $scrollScript = @'
(() => {
  const body = window.__ti.body();
  const row = window.__ti.rows().find(r => r.dataset.resourceId === '11' && r.dataset.rowId.indexOf('im_') === 0);
  if (!row) return { error: 'image row for 11 not found' };
  row.scrollIntoView({ block: 'center' });
  return { id: row.dataset.rowId, state: row.dataset.miThumb };
})()
'@
    $imgRow = JsVal $scrollScript
    Assert-True (-not $imgRow.error) 'replace: image row for resource 11 exists'
    Wait-Motion { (Invoke-Js "(function(){const r=window.__ti.row('$($imgRow.id)');return r && r.dataset.miThumb === 'ready';})()") -eq 'true' } 6
    $imgThumb = JsVal "window.__ti.thumb('$($imgRow.id)')"
    Assert-Equal $imgThumb.hash $newThumb.hash 'replace: image resource row refreshed to same replaced pixels'
    Invoke-Js "window.__ti.body().scrollTop = 0; 'ok'" | Out-Null

    # reset dynamic objects restores original previews
    Invoke-Js "document.getElementById('btnResetDynTop').click(); 'ok'" | Out-Null
    $resetWatch = [Diagnostics.Stopwatch]::StartNew()
    $resetOk = $false
    $restored = $null
    while ($resetWatch.Elapsed.TotalSeconds -lt 8) {
        $restored = JsVal "window.__ti.thumb('sp_0')"
        if ($restored -and $restored.hash -ne $newThumb.hash -and $restored.opaque -eq 0 -and $restored.transparent -gt 0) { $resetOk = $true; break }
        [Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 60
    }
    Assert-True $resetOk 'reset: thumbnail reloads the original semi-transparent asset'
    Assert-True ($restored.visible -gt 300 -and [Math]::Abs($restored.visible - $origThumb.visible) -le 24) 'reset: restored thumbnail matches original alpha coverage'
    Assert-True (-not (JsBool "(function(){const p=window.__ti.footerPixel();return p && p[0]>240 && p[1]<20 && p[2]>240;})()")) 'reset: footer preview no longer shows replaced pixels'

    # ---- 8. close / reopen keeps state and double-click still works ----
    Invoke-Js "document.getElementById('btnStructClose').click(); 'ok'" | Out-Null
    Start-Sleep -Milliseconds 80
    [Windows.Forms.Application]::DoEvents()
    Assert-True (-not (JsBool "document.getElementById('structPanel').classList.contains('show')")) 'close: panel hidden'
    Invoke-Js "document.getElementById('btnStruct').click(); 'ok'" | Out-Null
    Wait-Motion { (Invoke-Js "document.getElementById('structPanel').classList.contains('show')") -eq 'true' } 4
    Wait-Motion { (Invoke-Js "document.querySelector('#structFooter .mi-preview-media')?.dataset.state === 'ready'") -eq 'true' } 6
    Assert-Equal (JsVal "window.__ti.stats().selectedId") 'sp_0' 'reopen: selection kept'
    Assert-True ((JsBool "document.querySelectorAll('#structBody .s-row.selected').length === 1") -eq $true) 'reopen: selected row highlight restored'
    $reopenEdit = JsVal "(function(){const r=window.__ti.row('sp_0'); window.__ti.mouse(r,'dblclick',5,5); const open1=!!document.querySelector('#structBody .s-inline-edit'); window.__ti.mouse(window.__ti.row('sp_0'),'dblclick',5,5); const open2=!!document.querySelector('#structBody .s-inline-edit'); return {open1,open2};})()"
    Assert-True ($reopenEdit.open1 -eq $true -and $reopenEdit.open2 -eq $false) 'reopen: double-click toggles inline edit once (no duplicate listeners)'

    # ---- 9. panel resize: compact footer does not block timeline ----
    $resizeScript = @'
(() => {
  const panel = document.getElementById('structPanel');
  const handle = document.getElementById('structResizeL');
  const pr = panel.getBoundingClientRect();
  window.__ti.mouse(handle, 'mousedown', pr.left + 2, pr.top + 40);
  window.__ti.mouse(document, 'mousemove', pr.left + 78, pr.top + 40);
  window.__ti.mouse(document, 'mouseup', pr.left + 78, pr.top + 40);
  return { narrow: panel.getBoundingClientRect().width };
})()
'@
    $rs = JsVal $resizeScript
    Start-Sleep -Milliseconds 180
    [Windows.Forms.Application]::DoEvents()
    $rsState = JsVal @'
(() => {
  const panel = document.getElementById('structPanel');
  return {
    narrow: panel.getBoundingClientRect().width,
    compact: panel.classList.contains('mi-compact'),
    mediaDisplay: getComputedStyle(document.querySelector('#structFooter .mi-preview-media')).display,
    gap: document.getElementById('controls').getBoundingClientRect().top - panel.getBoundingClientRect().bottom
  };
})()
'@
    Assert-True ($rs.narrow -lt 290) 'resize: panel can shrink below 290px'
    Assert-True ($rsState.compact -eq $true) 'resize: narrow panel enters compact footer mode'
    Assert-Equal $rsState.mediaDisplay 'none' 'resize: compact mode collapses preview image'
    Assert-True ($rsState.gap -ge 0) 'resize: panel footer stays above the timeline'
    Invoke-Js @'
(() => {
  const panel = document.getElementById('structPanel');
  const handle = document.getElementById('structResizeL');
  const pr = panel.getBoundingClientRect();
  window.__ti.mouse(handle, 'mousedown', pr.left + 2, pr.top + 40);
  window.__ti.mouse(document, 'mousemove', pr.left - 80, pr.top + 40);
  window.__ti.mouse(document, 'mouseup', pr.left - 80, pr.top + 40);
  return 'ok';
})()
'@ | Out-Null
    Start-Sleep -Milliseconds 180
    [Windows.Forms.Application]::DoEvents()
    $rs2 = JsVal "({width: document.getElementById('structPanel').getBoundingClientRect().width, compact: document.getElementById('structPanel').classList.contains('mi-compact')})"
    Assert-True ($rs2.width -gt 300 -and $rs2.compact -eq $false) 'resize: widening restores full footer preview'

    # ---- 10. near window edge popover flips/moves inside panel ----
    $script:win.Width = 580
    Start-Sleep -Milliseconds 200
    [Windows.Forms.Application]::DoEvents()
    Invoke-Js "window.__ti.hoverRow('$hoverTarget'); 'ok'" | Out-Null
    Wait-Motion { (JsVal "document.getElementById('miPopover').classList.contains('show')") -eq $true } 4
    $edge = JsVal "({pop: document.getElementById('miPopover').getBoundingClientRect(), panel: document.getElementById('structPanel').getBoundingClientRect(), vw: document.documentElement.clientWidth})"
    Assert-True ($edge.pop.left -ge ($edge.panel.left - 1) -and $edge.pop.right -le ($edge.panel.right + 1)) 'hover: near window edge popover moves inside panel'
    Invoke-Js "window.__ti.unhoverRow('$hoverTarget'); 'ok'" | Out-Null
    $script:win.Width = 1000
    Start-Sleep -Milliseconds 200
    [Windows.Forms.Application]::DoEvents()

    # ---- 11. continuous file switch discards stale work ----
    $statsBeforeSwitch = JsVal "window.__ti.stats()"
    $twitterB64 = Read-Base64 $twitterPath
    $twitterSize = (Get-Item -LiteralPath $twitterPath).Length
    Send-LoadBase64 $twitterB64 $twitterSize
    Wait-Rows 18 'H1.vector'
    Wait-Motion { (Invoke-Js "window.__miStats().pending === 0 && window.__miStats().running === 0") -eq 'true' } 8
    $statsAfterSwitch = JsVal "window.__ti.stats()"
    Assert-True ($statsAfterSwitch.generation -gt $statsBeforeSwitch.generation) 'switch: inspector generation advanced'
    Assert-Equal $statsAfterSwitch.cacheSize 0 'switch: previous file cache cleared'
    Assert-True ($statsAfterSwitch.closed -ge $statsBeforeSwitch.ready) 'switch: previous bitmaps released'
    Assert-Equal $statsAfterSwitch.selectedId '' 'switch: selection cleared on new file'
    Assert-True ((JsVal "(document.querySelector('#structFooter .mi-preview') === null)") -eq $true) 'switch: footer returns to hint'
    Assert-True (-not (JsBool "document.getElementById('miPopover').classList.contains('show')")) 'switch: popover hidden'
    $vectorStates = JsVal "Array.from(document.querySelectorAll('#structBody .s-row .s-thumb')).slice(0,6).map(e=>e.dataset.state)"
    Assert-True (@($vectorStates | Where-Object { $_ -eq 'vector' }).Count -ge 4) 'TwitterHeart: vector rows show vector placeholders'
    $loadsTwitter = (JsVal "window.__ti.stats().loads")
    Invoke-Js "window.__ti.row('sp_0').click(); 'ok'" | Out-Null
    Start-Sleep -Milliseconds 80
    [Windows.Forms.Application]::DoEvents()
    $vecFooter = JsVal "({text: document.getElementById('structFooter').innerText, state: document.querySelector('#structFooter .mi-preview-media').dataset.state, loads: window.__ti.stats().loads})"
    Assert-Equal $vecFooter.state 'vector' 'TwitterHeart: footer shows vector placeholder'
    Assert-True ($vecFooter.text -match '矢量' -and $vecFooter.text -match '没有位图原始素材') 'TwitterHeart: footer explains why no pixels exist'
    Assert-Equal $vecFooter.loads $loadsTwitter 'TwitterHeart: vector rows request no bitmap loads'
    Save-Shot 'twitter-heart-zh.png'
    Invoke-Js "window.__ti.hoverRow('sp_0'); 'ok'" | Out-Null
    Wait-Motion { (Invoke-Js "document.getElementById('miPopover').classList.contains('show')") -eq 'true' } 4
    $vecPop = JsVal "({state: document.querySelector('#miPopover .mi-popover-media').dataset.state, text: document.getElementById('miPopover').innerText})"
    Assert-Equal $vecPop.state 'vector' 'TwitterHeart: hover popover uses vector placeholder'
    Assert-True ($vecPop.text -match '矢量图层') 'TwitterHeart: hover popover explains missing pixel source'
    Invoke-Js "window.__ti.unhoverRow('sp_0'); 'ok'" | Out-Null

    # rapid file switch: stale async parse results must not overwrite the latest file
    $roseB64 = Read-Base64 $rosePath
    $roseSize = (Get-Item -LiteralPath $rosePath).Length
    Send-LoadBase64 $twitterB64 $twitterSize
    Send-LoadBase64 $roseB64 $roseSize
    Wait-Rows 214 '11'
    Start-Sleep -Milliseconds 900
    [Windows.Forms.Application]::DoEvents()
    Assert-True ((JsBool "document.querySelectorAll('#structBody .s-row[data-row-id]').length === 214 && document.querySelector('#structBody .s-row .s-name-text').textContent === '11'") -eq $true) 'rapid switch: last file wins, stale parse discarded'
    Wait-Motion { (Invoke-Js "window.__miStats().ready >= 3 && window.__miStats().pending === 0 && window.__miStats().running === 0") -eq 'true' } 12

    # ---- 12. matteBitmap 1.x sample ----
    $matteB64 = Read-Base64 $mattePath
    $matteSize = (Get-Item -LiteralPath $mattePath).Length
    Send-LoadBase64 $matteB64 $matteSize
    Wait-Rows 5 'dengziqi.matte'
    Wait-Motion { (Invoke-Js "(function(){const r=window.__ti.row('sp_0');return r && r.dataset.miThumb === 'ready';})()") -eq 'true' } 10
    $matteThumb = JsVal "window.__ti.thumb('sp_0')"
    Assert-True ($matteThumb.visible -gt 0) 'matte 1.x: bitmap matte sprite has rendered thumbnail'
    $matteStates = JsVal "window.__ti.rows().map(r=>({id:r.dataset.rowId,state:r.dataset.miThumb,kind:r.querySelector('.s-type').textContent,res:r.dataset.resourceId}))"
    Assert-Equal (@($matteStates | Where-Object { $_.state -eq 'vector' }).Count) 3 'matte 1.x: three vector shapes use vector placeholder'
    Assert-True (@($matteStates | Where-Object { $_.id -like 'im_*' -and $_.res -eq 'dengziqi.matte' }).Count -eq 1) 'matte 1.x: image row keyed by matte resource id'
    Invoke-Js "window.__ti.row('sp_1').click(); 'ok'" | Out-Null
    Start-Sleep -Milliseconds 80
    [Windows.Forms.Application]::DoEvents()
    $matteFooter = JsVal "(document.getElementById('structFooter').innerText)"
    Assert-True ($matteFooter -match '遮罩键' -and $matteFooter -match 'dengziqi\.matte') 'matte 1.x: footer shows matte relation attribute'
    Invoke-Js "window.__ti.row('sp_0').click(); 'ok'" | Out-Null
    Start-Sleep -Milliseconds 150
    [Windows.Forms.Application]::DoEvents()
    $m2 = JsVal "document.getElementById('structFooter').innerText"
    Assert-True ($m2 -match '250 × 300') 'matte 1.x: bitmap matte footer shows natural size'
    Save-Shot 'matte-1x-zh.png'

    # ---- 13. missing resource fixture ----
    $missingB64 = Read-Base64 $missingPath
    $missingSize = (Get-Item -LiteralPath $missingPath).Length
    Send-LoadBase64 $missingB64 $missingSize
    Wait-Rows 6 'dengziqi.matte'
    Wait-Motion { (Invoke-Js "window.__miStats().pending === 0 && window.__miStats().running === 0") -eq 'true' } 10
    $missInfo = JsVal @'
(() => {
  const r = window.__ti.rowByName('ghost.matte');
  if (!r) return { error: 'ghost row missing' };
  const slot = r.querySelector('.s-thumb');
  const state = slot ? slot.dataset.state : '';
  r.click();
  return { id: r.dataset.rowId, state, footerText: document.getElementById('structFooter').innerText,
           footerState: document.querySelector('#structFooter .mi-preview-media').dataset.state };
})()
'@
    Assert-True (-not $missInfo.error) 'missing: fixture contains ghost sprite row'
    Assert-Equal $missInfo.state 'missing' 'missing: row shows missing-resource placeholder'
    Assert-Equal $missInfo.footerState 'missing' 'missing: footer uses missing placeholder'
    Assert-True ($missInfo.footerText -match '缺失资源' -and $missInfo.footerText -match '未找到') 'missing: footer explains missing resource'
    Invoke-Js "window.__ti.hoverRow('$($missInfo.id)'); 'ok'" | Out-Null
    Wait-Motion { (Invoke-Js "document.getElementById('miPopover').classList.contains('show')") -eq 'true' } 4
    $missPop = JsVal "({state: document.querySelector('#miPopover .mi-popover-media').dataset.state, text: document.getElementById('miPopover').innerText})"
    Assert-Equal $missPop.state 'missing' 'missing: hover popover uses missing placeholder'
    Assert-True ($missPop.text -match '缺失资源') 'missing: hover popover explains missing resource'
    Save-Shot 'missing-resource-zh.png'
    Invoke-Js "window.__ti.unhoverRow('$($missInfo.id)'); 'ok'" | Out-Null

    # ---- 14. audio-only fixture ----
    $audioBytes = [Convert]::FromBase64String($audioFixtureBase64)
    Send-LoadBase64 $audioFixtureBase64 $audioBytes.Length
    Wait-Rows 1 'bgm'
    $audioInfo = JsVal @'
(() => {
  const r = window.__ti.row('au_0');
  const slot = r && r.querySelector('.s-thumb');
  if (!r) return { error: 'no audio row' };
  const state = slot ? slot.dataset.state : '';
  r.click();
  return { state, footerText: document.getElementById('structFooter').innerText,
           footerState: document.querySelector('#structFooter .mi-preview-media').dataset.state };
})()
'@
    Assert-Equal $audioInfo.state 'audio' 'audio: row shows audio placeholder'
    Assert-Equal $audioInfo.footerState 'audio' 'audio: footer uses audio placeholder'
    Assert-True ($audioInfo.footerText -match '音频轨道' -and $audioInfo.footerText -match '没有图像预览') 'audio: footer explains why there is no image'
    Invoke-Js "window.__ti.hoverRow('au_0'); 'ok'" | Out-Null
    Wait-Motion { (Invoke-Js "document.getElementById('miPopover').classList.contains('show')") -eq 'true' } 4
    $audioPop = JsVal "document.querySelector('#miPopover .mi-popover-media').dataset.state"
    Assert-Equal $audioPop 'audio' 'audio: hover popover uses audio placeholder'
    Save-Shot 'audio-zh.png'
    Invoke-Js "window.__ti.unhoverRow('au_0'); 'ok'" | Out-Null

    # ---- 15. Core synthetic tests: cache limit, concurrency, generation, URL revoke ----
    $coreScript = @'
(async () => {
  const host = document.createElement('div');
  host.id = 'miTestHost';
  host.style.cssText = 'position:fixed;left:-2000px;top:0;width:320px;height:260px;display:flex;flex-direction:column;font:11px sans-serif;';
  host.innerHTML = '<div id="miTestPanel" style="position:relative;width:320px;height:260px;border:1px solid #444;">' +
    '<div id="miTestBody" style="height:70px;overflow-y:auto;box-sizing:border-box;"></div>' +
    '<div id="miTestFooter" style="height:30px;"></div></div>';
  document.body.appendChild(host);
  const panel = host.querySelector('#miTestPanel');
  const body = host.querySelector('#miTestBody');
  const footer = host.querySelector('#miTestFooter');
  const makeUrl = color => {
    const c = document.createElement('canvas'); c.width = 12; c.height = 12;
    const g = c.getContext('2d'); g.fillStyle = color; g.fillRect(0, 0, 12, 12);
    return c.toDataURL('image/png');
  };
  const colors = ['#ff0000','#00ff00','#0000ff','#ffff00','#ff00ff','#00ffff','#ff8800','#8800ff','#00ff88','#884400','#4488ff','#ff4488'];
  const urls = colors.map(makeUrl);
  const renderRows = list => {
    body.innerHTML = list.map(it => '<div class="s-row" data-row-id="' + it.id + '" style="height:34px;display:flex;align-items:center;gap:6px;"><span class="s-thumb"></span><span class="s-name-text">' + it.name + '</span></div>').join('');
  };
  const makeItems = (prefix, count, offset) => Array.from({ length: count }, (_, i) => ({
    id: prefix + i, name: prefix + i, kind: 'fake', typeLabel: 'Fake', resourceId: 'r' + ((i + offset) % urls.length), placeholder: null, attrs: []
  }));
  const out = {};

  // concurrency + cache limit
  let items = makeItems('a', 12, 0);
  renderRows(items);
  const insp = MotionInspector.create({
    panel, body, footer, labels: { hint: 'hint', source: 'src', sourceNote: 'note', loading: '...' },
    cacheLimit: 8, maxConcurrency: 2, hoverDelay: 1,
    resolve: id => ({ dataUrl: urls[Number(id.slice(1)) % urls.length] })
  });
  insp.setOpen(true);
  insp.setItems(items);
  const wait = ms => new Promise(r => setTimeout(r, ms));
  await wait(120);
  out.initialReady = insp.stats().ready;
  out.maxRunning = insp.stats().maxRunning;
  // Scroll through to load every visible batch
  for (let pos = 0; pos <= body.scrollHeight; pos += 34) {
    body.scrollTop = pos;
    body.dispatchEvent(new Event('scroll'));
    await wait(60);
    await wait(20);
  }
  for (let i = 0; i < 200; i++) {
    const s = insp.stats();
    if (!s.pending && !s.running) break;
    await wait(25);
  }
  await wait(60);
  const st1 = insp.stats();
  out.cacheSize = st1.cacheSize;
  out.evicted = st1.evicted;
  out.loads = st1.loads;
  out.ready = st1.ready;

  // URL revoke + dispose closes bitmaps
  window.__revoked = 0;
  window.__origRevoke = URL.revokeObjectURL;
  URL.revokeObjectURL = function(u) { window.__revoked++; return window.__origRevoke.call(URL, u); };
  const panel2 = document.createElement('div');
  const body2 = document.createElement('div');
  const footer2 = document.createElement('div');
  panel2.style.cssText = 'position:fixed;left:-2000px;top:0;width:300px;height:200px;display:flex;flex-direction:column;';
  body2.style.cssText = 'flex:1;overflow:auto;height:60px;';
  footer2.style.cssText = 'height:28px;';
  panel2.append(body2, footer2);
  host.appendChild(panel2);
  const bmpBlob = await (await fetch(urls[0])).blob();
  const objUrl = URL.createObjectURL(bmpBlob);
  body2.innerHTML = '<div class="s-row" data-row-id="u0" style="height:34px;"><span class="s-thumb"></span><span class="s-name-text">u0</span></div>';
  const insp2 = MotionInspector.create({
    panel: panel2, body: body2, footer: footer2, labels: { hint: 'h' },
    resolve: () => ({ url: objUrl, revoke: true })
  });
  insp2.setOpen(true);
  insp2.setItems([{ id: 'u0', name: 'u0', kind: 'fake', typeLabel: 'Fake', resourceId: 'u', attrs: [] }]);
  await wait(150);
  out.urlReady = insp2.stats().ready;
  out.revoked = window.__revoked;
  insp2.dispose();
  out.closedAfterDispose = insp2.stats().closed;

  // generation: stale async result dropped
  const panel3 = document.createElement('div');
  const body3 = document.createElement('div');
  const footer3 = document.createElement('div');
  panel3.style.cssText = 'position:fixed;left:-2000px;top:0;width:300px;height:200px;display:flex;flex-direction:column;';
  body3.style.cssText = 'flex:1;overflow:auto;height:60px;';
  footer3.style.cssText = 'height:28px;';
  panel3.append(body3, footer3);
  host.appendChild(panel3);
  let slowId = 'slow';
  body3.innerHTML = '<div class="s-row" data-row-id="g0" style="height:34px;"><span class="s-thumb"></span><span class="s-name-text">g0</span></div>';
  const insp3 = MotionInspector.create({
    panel: panel3, body: body3, footer: footer3, labels: { hint: 'h' },
    resolve: id => id === 'old' ? new Promise(res => setTimeout(() => res({ dataUrl: urls[1] }), 250)) : ({ dataUrl: urls[2] })
  });
  insp3.setOpen(true);
  insp3.setItems([{ id: 'g0', name: 'g0', kind: 'fake', typeLabel: 'Fake', resourceId: 'old', attrs: [] }]);
  await wait(30);
  insp3.beginFile();
  body3.innerHTML = '<div class="s-row" data-row-id="g0" style="height:34px;"><span class="s-thumb"></span><span class="s-name-text">g0</span></div>';
  insp3.setItems([{ id: 'g0', name: 'g0', kind: 'fake', typeLabel: 'Fake', resourceId: 'new', attrs: [] }]);
  await wait(350);
  const st3 = insp3.stats();
  out.stale = { ready: st3.ready, cacheSize: st3.cacheSize, generation: st3.generation, loads: st3.loads };
  const thumbReady = !!body3.querySelector('.s-thumb canvas');
  out.stale.thumbReady = thumbReady;
  insp3.dispose();
  insp.dispose();
  URL.revokeObjectURL = window.__origRevoke;
  host.remove();
  return out;
})()
'@
    Invoke-Js "window.__coreResult = null; ($coreScript).then(r => { window.__coreResult = r; }, e => { window.__coreResult = { error: String(e) }; }); 'started'" | Out-Null
    Wait-Motion { (Invoke-Js "window.__coreResult !== null") -eq 'true' } 15
    $core = JsVal "window.__coreResult"
    Assert-True (-not $core.error) 'core synthetic: run completed'
    Assert-True ($core.maxRunning -le 2 -and $core.maxRunning -ge 1) 'core synthetic: concurrency capped at maxConcurrency'
    Assert-True ($core.cacheSize -le 8) 'core synthetic: cache stays within cacheLimit'
    Assert-True ($core.evicted -ge 1) 'core synthetic: old entries evicted while scrolling'
    Assert-True ($core.loads -ge 10) 'core synthetic: all resources requested through scroll'
    Assert-Equal $core.urlReady 1 'core synthetic: object URL source decoded'
    Assert-True ($core.revoked -ge 1) 'core synthetic: temporary object URL revoked after fetch'
    Assert-True ($core.closedAfterDispose -ge 1) 'core synthetic: dispose closes decoded bitmaps'
    Assert-Equal $core.stale.ready 1 'core synthetic: only current-generation resource ready'
    Assert-Equal $core.stale.cacheSize 1 'core synthetic: stale async result not cached'
    Assert-True ($core.stale.thumbReady -eq $true) 'core synthetic: current generation thumbnail rendered'

    Close-Panel

    # ---- 16. English locale quick check ----
    [Threading.Thread]::CurrentThread.CurrentUICulture = [Globalization.CultureInfo]::GetCultureInfo('en-US')
    [Threading.Thread]::CurrentThread.CurrentCulture = [Globalization.CultureInfo]::GetCultureInfo('en-US')
    Open-Panel (Join-Path $samples 'rose.svga')
    Invoke-Js "document.getElementById('btnStruct').click(); 'ok'" | Out-Null
    Wait-Motion { (Invoke-Js "window.__miStats().ready >= 2") -eq 'true' } 10
    Invoke-Js "window.__ti.row('sp_0').click(); 'ok'" | Out-Null
    Wait-Motion { (Invoke-Js "document.querySelector('#structFooter .mi-preview-media')?.dataset.state === 'ready'") -eq 'true' } 6
    $enFooter = [string](JsVal "document.getElementById('structFooter').innerText")
    Assert-True ($enFooter -match 'Original asset' -and $enFooter -match 'Raw bitmap only') 'en-US: footer labels use English translations'
    Assert-True ($enFooter -notmatch '原始素材') 'en-US: no Chinese source label leaks'
    Invoke-Js "document.getElementById('btnStructClose').click(); 'ok'" | Out-Null
    $script:win.Width = 580
    Start-Sleep -Milliseconds 200
    [Windows.Forms.Application]::DoEvents()
    Invoke-Js "document.getElementById('btnStruct').click(); 'ok'" | Out-Null
    Start-Sleep -Milliseconds 250
    [Windows.Forms.Application]::DoEvents()
    Invoke-Js "window.__ti.hoverRow('sp_0'); 'ok'" | Out-Null
    Wait-Motion { (JsVal "document.getElementById('miPopover').classList.contains('show')") -eq $true } 4
    $savePath = Join-Path $OutDir 'rose-en.png'
    Save-Shot 'rose-en.png'
    Assert-True (Test-Path -LiteralPath $savePath) 'en-US: screenshot saved'
    Close-Panel

    # ---- 17. Phase 1B/2/3: resources, multi-select, locate, hide/isolate, overlay, export, Esc ----
    [Threading.Thread]::CurrentThread.CurrentUICulture = [Globalization.CultureInfo]::GetCultureInfo('zh-CN')
    [Threading.Thread]::CurrentThread.CurrentCulture = [Globalization.CultureInfo]::GetCultureInfo('zh-CN')
    Open-Panel $rosePath
    Invoke-Js "document.getElementById('btnStruct').click(); 'ok'" | Out-Null
    Wait-Motion { (Invoke-Js "window.__miStats().ready >= 2") -eq 'true' } 10

    # resource tab grid + dedupe + reference reverse lookup
    $resTab = JsVal @'
(() => {
  const tab = document.querySelector('.mi-tab[data-mi-tab="resources"]');
  tab.click();
  const stats = window.__miStats();
  const cells = Array.from(document.querySelectorAll('.mi-res-cell'));
  return {
    activeTab: stats.activeTab,
    resourceCount: stats.resourceCount,
    cells: cells.length,
    gridMode: document.getElementById('structPanel').classList.contains('mi-resources-mode'),
    gridVisible: getComputedStyle(document.querySelector('.mi-resource-view')).display !== 'none',
    ids: cells.map(c => c.dataset.resourceId)
  };
})()
'@
    Assert-Equal $resTab.activeTab 'resources' 'resources: tab activates resources view'
    Assert-Equal $resTab.cells $resTab.resourceCount 'resources: grid has one cell per unique resource'
    Assert-True ($resTab.gridMode -eq $true -and $resTab.gridVisible -eq $true) 'resources: grid replaces layer list'
    Assert-True (@($resTab.ids | Where-Object { $_ -eq '11' }).Count -eq 1) 'resources: resource 11 is unique in grid'
    $srcCell = JsVal @'
(() => {
  const cells = Array.from(document.querySelectorAll('.mi-res-cell'));
  const cell = cells.find(c => c.dataset.resourceId === '11');
  if (!cell) return { error: 'missing 11' };
  cell.click();
  return { clicked: true };
})()
'@
    Assert-True (-not $srcCell.error) 'resources: resource 11 cell exists'
    Wait-Motion { (Invoke-Js "document.querySelector('#structFooter .mi-preview-media')?.dataset.state === 'ready'") -eq 'true' } 8
    $resFooter = JsVal @'
(() => {
  const f = document.getElementById('structFooter');
  return {
    text: f.innerText,
    refs: f.querySelectorAll('.mi-ref-btn').length,
    title: f.querySelector('.mi-ref-title') ? f.querySelector('.mi-ref-title').textContent : ''
  };
})()
'@
    Assert-True ($resFooter.refs -ge 2) 'resources: footer lists reverse-reference layers'
    Assert-True ($resFooter.text -match '原始素材' -and $resFooter.text -match '仅原始位图') 'resources: footer preview labels raw asset source'
    Save-Shot 'rose-zh-resources.png'
    $refJump = JsVal @'
(() => {
  const btn = document.querySelector('#structFooter .mi-ref-btn');
  const refName = btn ? btn.textContent : '';
  if (btn) btn.click();
  const stats = window.__miStats();
  const sel = stats.selectedId;
  const row = document.querySelector('#structBody .s-row[data-row-id="' + sel + '"]');
  return { refName, activeTab: stats.activeTab, selectedId: sel, rowSelected: !!row && row.classList.contains('selected'), layersVisible: getComputedStyle(document.getElementById('structBody')).display !== 'none' };
})()
'@
    Assert-Equal $refJump.activeTab 'layers' 'resources: reference click returns to layers tab'
    Assert-True ($refJump.selectedId -ne '') 'resources: reference click selects a layer'
    Assert-True ($refJump.rowSelected -eq $true -and $refJump.layersVisible -eq $true) 'resources: referenced layer row is visible and selected'
    Save-Shot 'rose-zh-ref-jump.png'

    # multi-select with Ctrl, badge, actions, multi-export
    $multiScript = @'
(() => {
  window.__svgaInspector.clearSelection();
  window.__exportCalls = [];
  window.__motionExportAsset = function(blob, name) {
    window.__exportCalls.push({ name: name, size: blob.size, type: blob.type });
    return Promise.resolve();
  };
  const rows = window.__ti.rows().filter(r => r.dataset.resourceId === '11' || (r.dataset.resourceId && r.dataset.resourceId.indexOf('37924fff') === 0));
  if (rows.length < 2) return { error: 'need two rows', got: rows.length };
  rows[0].click();
  rows[1].dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true, ctrlKey: true }));
  const stats = window.__miStats();
  const badge = document.querySelector('#structFooter .mi-multi-badge');
  const actions = Array.from(document.querySelectorAll('#structFooter .mi-action')).map(b => b.dataset.miAction);
  return {
    ids: stats.selectedIds, multi: stats.multiSelected, selectedCount: stats.selectedIds.length,
    domSelected: document.querySelectorAll('#structBody .s-row.selected').length,
    badge: badge ? badge.textContent : '', actions: actions
  };
})()
'@
    $multi = JsVal $multiScript
    Assert-True (-not $multi.error) 'multi: two different resource layers available'
    Assert-Equal $multi.selectedCount 2 'multi: Ctrl-click selects two layers'
    Assert-Equal $multi.multi $true 'multi: stats reports multiSelected'
    Assert-Equal $multi.domSelected 2 'multi: two rows highlighted'
    Assert-True ($multi.badge -match '2') 'multi: footer shows selected count badge'
    Assert-True (@($multi.actions | Where-Object { $_ -eq 'locate' }).Count -eq 1) 'multi: locate action is offered'
    Assert-True (@($multi.actions | Where-Object { $_ -eq 'hide' }).Count -eq 1) 'multi: hide action is offered'
    Assert-True (@($multi.actions | Where-Object { $_ -eq 'export' }).Count -eq 1) 'multi: export action is offered'

    Invoke-Js "document.querySelector('#structFooter .mi-action[data-mi-action=export]').click(); 'ok'" | Out-Null
    Wait-Motion { (Invoke-Js "window.__exportCalls.length >= 2") -eq 'true' } 8
    $exportCalls = JsVal "window.__exportCalls"
    $expNames = @($exportCalls | ForEach-Object { $_.name } | Select-Object -Unique)
    Assert-True ($exportCalls.Count -ge 2 -and $expNames.Count -ge 2) 'export: multi-selected distinct resources exported once each'
    Assert-True (@($exportCalls | Where-Object { $_.size -gt 100 }).Count -ge 2) 'export: exported blobs contain image bytes'
    Assert-True (@($exportCalls | Where-Object { $_.name -match '\.(png|jpg|webp|gif)$' }).Count -ge 2) 'export: exported assets keep image extensions'

    # multi-hide toggles both and restores
    Invoke-Js "document.querySelector('#structFooter .mi-action[data-mi-action=hide]').click(); 'ok'" | Out-Null
    Wait-Motion { (Invoke-Js "window.__svgaVisibility().hidden.length === 2") -eq 'true' } 5
    $multiHidden = JsVal "({ vis: window.__svgaVisibility(), hiddenRows: document.querySelectorAll('#structBody .s-row.mi-layer-hidden').length, actionText: document.querySelector('#structFooter .mi-action[data-mi-action=hide]').textContent })"
    Assert-Equal @($multiHidden.vis.hidden).Count 2 'multi-hide: both selected sprites hidden'
    Assert-Equal $multiHidden.hiddenRows 2 'multi-hide: hidden rows get visual class'
    Assert-True ($multiHidden.actionText -match '显示') 'multi-hide: action text switches to show'
    Invoke-Js "document.querySelector('#structFooter .mi-action[data-mi-action=hide]').click(); 'ok'" | Out-Null
    Wait-Motion { (Invoke-Js "window.__svgaVisibility().hidden.length === 0") -eq 'true' } 5
    Assert-Equal (JsVal "document.querySelectorAll('#structBody .s-row.mi-layer-hidden').length") 0 'multi-hide: second click restores both sprites'

    # solo + alpha frame modification + restore
    $soloScript = @'
(() => {
  window.__svgaInspector.clearSelection();
  window.__ti.row('sp_0').click();
  const before = { sp0: window.__svgaDebug('sp_0'), sp1: window.__svgaDebug('sp_1') };
  const iso = document.querySelector('#structFooter .mi-action[data-mi-action="isolate"]');
  if (!iso) return { error: 'no isolate action', before };
  iso.click();
  const after = { sp0: window.__svgaDebug('sp_0'), sp1: window.__svgaDebug('sp_1'), vis: window.__svgaVisibility() };
  return { before, after };
})()
'@
    $solo1 = JsVal $soloScript
    Assert-True (-not $solo1.error) 'solo: isolate action available'
    Wait-Motion { (JsVal "window.__svgaVisibility().solo") -eq 'sp_0' } 4
    $soloState = JsVal "({ vis: window.__svgaVisibility(), sp0: window.__svgaDebug('sp_0'), sp1: window.__svgaDebug('sp_1'), btn: document.querySelector('#structFooter .mi-action[data-mi-action=isolate]').textContent })"
    Assert-Equal $soloState.vis.solo 'sp_0' 'solo: solo state tracks selected sprite'
    Assert-Equal $soloState.sp0.hiddenByState $false 'solo: target sprite stays visible'
    Assert-Equal $soloState.sp1.hiddenByState $true 'solo: other sprites are hidden by state'
    Assert-True ($soloState.btn -match '退出独显') 'solo: button label switches to exit isolate'
    if ($soloState.sp1.currentAlpha -ne $null) {
        Assert-Equal $soloState.sp1.currentAlpha 0 'solo: non-solo frame alpha overridden to 0'
    }
    Save-Shot 'rose-zh-solo.png'
    Invoke-Js "document.querySelector('#structFooter .mi-action[data-mi-action=isolate]').click(); 'ok'" | Out-Null
    Wait-Motion { (JsVal "window.__svgaVisibility().solo") -eq '' } 4
    $soloOff = JsVal "({ vis: window.__svgaVisibility(), sp1: window.__svgaDebug('sp_1') })"
    Assert-Equal @($soloOff.vis.hidden).Count 0 'solo: exiting isolate clears visibility state'
    Assert-Equal $soloOff.sp1.hiddenByState $false 'solo: exiting isolate restores other sprites'

    # pause, then locate a sprite whose first visible frame is not current
    $locatePrep = JsVal @'
(() => {
  if (window.__svgaDebug('sp_0').playing) document.getElementById('btnPlayPause').click();
  window.__svgaInspector.clearSelection();
  const rows = window.__ti.rows();
  for (const r of rows) {
    const id = r.dataset.rowId;
    if (id.indexOf('sp_') !== 0) continue;
    const d = window.__svgaDebug(id);
    if (d.firstVisible > 0 && d.frame !== d.firstVisible && d.currentAlpha !== null && d.currentAlpha < 0.05) {
      window.__svgaInspector.clearSelection();
      r.click();
      return { id, first: d.firstVisible, frame: d.frame, selected: window.__miStats().selectedId };
    }
  }
  return { id: '', first: -1, frame: -1, selected: '' };
})()
'@
    Assert-True ($locatePrep.id -ne '') 'locate: found sprite whose first visible frame differs from current'
    Assert-Equal $locatePrep.selected $locatePrep.id 'locate: row click selected the located sprite'
    Wait-Motion { (Invoke-Js "!!document.querySelector('#structFooter .mi-action[data-mi-action=locate]')") -eq 'true' } 4
    Invoke-Js "document.querySelector('#structFooter .mi-action[data-mi-action=locate]').click(); 'ok'" | Out-Null
    Wait-Motion { (Invoke-Js "window.__svgaDebug('$($locatePrep.id)').frame === $($locatePrep.first)") -eq 'true' } 5
    $locFrame = JsVal "window.__svgaDebug('$($locatePrep.id)').frame"
    Assert-Equal $locFrame $locatePrep.first 'locate: jumps to first visible frame'

    # overlay box follows selected sprite, hides on hide/reset
    $overlay = JsVal @'
(() => {
  window.__svgaInspector.clearSelection();
  window.__ti.row('sp_0').click();
  window.__svgaOverlay.refresh();
  const st = window.__svgaOverlay.stats();
  const box = document.querySelector('.mi-canvas-box');
  const canvas = document.getElementById('canvas').getBoundingClientRect();
  const rect = st.rect || null;
  return {
    visible: st.visible, rect, canvas: { l: canvas.left, t: canvas.top, r: canvas.right, b: canvas.bottom },
    display: box ? getComputedStyle(box).display : '', label: box ? box.textContent : ''
  };
})()
'@
    Assert-True ($overlay.visible -eq $true -and $overlay.rect.width -gt 0 -and $overlay.rect.height -gt 0) 'overlay: selected visible sprite shows canvas selection box'
    Assert-True ($overlay.rect.left -ge ($overlay.canvas.l - 3) -and $overlay.rect.top -ge ($overlay.canvas.t - 3) -and ($overlay.rect.left + $overlay.rect.width) -le ($overlay.canvas.r + 3) -and ($overlay.rect.top + $overlay.rect.height) -le ($overlay.canvas.b + 3)) 'overlay: selection box stays within canvas bounds'
    Save-Shot 'rose-zh-overlay.png'
    Invoke-Js "document.querySelector('#structFooter .mi-action[data-mi-action=hide]').click(); 'ok'" | Out-Null
    Wait-Motion { (Invoke-Js "window.__svgaVisibility().hidden.length === 1") -eq 'true' } 4
    Start-Sleep -Milliseconds 60
    [Windows.Forms.Application]::DoEvents()
    Assert-True ((JsVal "window.__svgaOverlay.stats().visible") -eq $false) 'overlay: hides when selected sprite is hidden'
    Invoke-Js "document.querySelector('#structFooter .mi-action[data-mi-action=hide]').click(); 'ok'" | Out-Null
    Wait-Motion { (Invoke-Js "window.__svgaVisibility().hidden.length === 0") -eq 'true' } 4
    Start-Sleep -Milliseconds 60
    [Windows.Forms.Application]::DoEvents()
    Assert-True ((JsVal "window.__svgaOverlay.stats().visible") -eq $true) 'overlay: returns after sprite is shown again'

    # Esc clears selection first and does not close the panel
    Invoke-Js "document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true, cancelable: true })); 'ok'" | Out-Null
    Start-Sleep -Milliseconds 60
    [Windows.Forms.Application]::DoEvents()
    $esc1 = JsVal "({ selected: window.__miStats().selectedId, panelOpen: document.getElementById('structPanel').classList.contains('show'), overlay: window.__svgaOverlay.stats().visible })"
    Assert-Equal $esc1.selected '' 'Esc: first press clears layer selection'
    Assert-Equal $esc1.panelOpen $true 'Esc: first press keeps inspector panel open'
    Assert-Equal $esc1.overlay $false 'Esc: selection box hides with selection'
    Close-Panel

    Write-Host ''
    Write-Host "TOTAL pass=$script:passCount fail=0"
} catch {
    $pass = $script:passCount
    Write-Host ("FAIL " + $_.Exception.Message) -ForegroundColor Red
    if ($_.ScriptStackTrace) { Write-Host $_.ScriptStackTrace -ForegroundColor DarkGray }
    try { if ($script:wv -and $script:wv.CoreWebView2) { Save-Shot 'failure.png' } } catch { }
    try { Close-Panel } catch { }
    Write-Host "TOTAL pass=$pass fail=1"
    $exitCode = 1
} finally {
    [Threading.Thread]::CurrentThread.CurrentUICulture = $origCulture
    [Threading.Thread]::CurrentThread.CurrentCulture = $origCulture
    if (Test-Path -LiteralPath $tempSettings) { Remove-Item -LiteralPath $tempSettings -Recurse -Force -ErrorAction SilentlyContinue }
}
if ($exitCode) { exit 1 }
exit 0
