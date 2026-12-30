using System;
using System.IO;
using System.Windows;
using QuickLook.Common.Plugin;

namespace QuickLook.Plugin.SvgaViewer
{
    internal sealed class Format : MotionCore.IFormat
    {
        public bool SupportsPath(string path) =>
            path.EndsWith(".svga", StringComparison.OrdinalIgnoreCase);

        public bool CanHandle(string path)
        {
            if (Directory.Exists(path)) return false;

            try
            {
                using (var fs = File.OpenRead(path))
                {
                    if (fs.Length < 4) return false;
                    var header = new byte[4];
                    fs.Read(header, 0, 4);
                    // 1.x: ZIP format (PK\x03\x04)
                    if (header[0] == 0x50 && header[1] == 0x4B &&
                        header[2] == 0x03 && header[3] == 0x04)
                        return true;
                    // 2.x: zlib format (0x78 followed by 0x01, 0x5E, 0x9C, or 0xDA)
                    if (header[0] == 0x78 && 
                        (header[1] == 0x01 || header[1] == 0x5E || 
                         header[1] == 0x9C || header[1] == 0xDA))
                        return true;
                    return false;
                }
            }
            catch
            {
                return false;
            }
        }

        public string TitleSuffix => "";
        public MotionCore.MotionShell Create(string path)
        {
            var panel = new SvgaViewerPanel();
            return panel;
        }
    }

#if !MOTION_BUNDLE
    public sealed class Plugin : MotionCore.Viewer
    {
        private static readonly Format Module = new Format();
        public Plugin() : base(600, 440) { }
        public override int Priority => 10;
        internal override MotionCore.IFormat Candidate(string path) => Module.SupportsPath(path) ? Module : null;
    }
#endif
}
