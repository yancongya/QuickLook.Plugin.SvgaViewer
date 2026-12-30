using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.Wpf;
using QuickLook.Common.Plugin;

namespace QuickLook.Plugin.SvgaViewer
{
    internal sealed class SvgaViewerPanel : MotionCore.MotionShell
    {

        public SvgaViewerPanel() : base("player.html", "SvgaViewer") { }

        protected override void Navigate(string htmlPath)
        {

            _webView.CoreWebView2.SetVirtualHostNameToFolderMapping(
                "assets.local",
                _webAssetsDir,
                CoreWebView2HostResourceAccessKind.Allow);

            OpenPlayer(htmlPath);
        }

        protected override void OnNavigationStarting(object sender, CoreWebView2NavigationStartingEventArgs e)
        {
            if (e.Uri.StartsWith("data:")) return;
            if (e.Uri.StartsWith("https://assets.local/")) return;
            if (e.Uri.StartsWith("file:")) return;
            e.Cancel = true;
        }

        protected override async Task SendFileToWebView()
        {
            if (string.IsNullOrEmpty(FilePath) || !File.Exists(FilePath))
            {
                ShowError("SVGA file not found.");
                return;
            }

            try
            {
                var bytes = File.ReadAllBytes(FilePath);
                var base64 = Convert.ToBase64String(bytes);

                var fileInfo = new System.IO.FileInfo(FilePath);
                var msg = new
                {
                    type = "loadFile",
                    jszipSrc = "https://assets.local/jszip.min.js",
                    svgaSrc = "https://assets.local/svga.min.js",
                    base64 = base64,
                    fileSize = fileInfo.Length
                };

                var jsonMsg = JsonSer.Serialize(msg);
                await _webView.CoreWebView2.ExecuteScriptAsync(
                    "window.postMessage(" + jsonMsg + ", '*');");
            }
            catch (Exception ex)
            {
                ShowError($"Failed to load file: {ex.Message}");
            }
        }

    }
}
