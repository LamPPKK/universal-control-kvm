<#
.SYNOPSIS
    Universal Control KVM — Windows User-Mode CH9329 Custom HID Clipboard Helper
.DESCRIPTION
    Runs purely in Windows user mode (no admin rights, no .sys driver, no LAN/Wi-Fi required).
    Opens the CH9329 Vendor-Defined Custom HID interface (UsagePage >= 0xFF00) and bridges
    UTF-8 text clipboards bidirectionally between Windows and macOS over the USB KVM cable.
#>
param(
    [int]$Vid = 0x1A86,
    [int]$Pid = 0xE129,
    [switch]$VerboseLog
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Drawing;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;
using Microsoft.Win32.SafeHandles;

namespace UniversalControlKVMHelper
{
    internal static class Native
    {
        public const int DIGCF_PRESENT = 0x00000002;
        public const int DIGCF_DEVICEINTERFACE = 0x00000010;
        public const uint GENERIC_READ = 0x80000000;
        public const uint GENERIC_WRITE = 0x40000000;
        public const uint FILE_SHARE_READ = 0x00000001;
        public const uint FILE_SHARE_WRITE = 0x00000002;
        public const uint OPEN_EXISTING = 3;
        public const uint FILE_FLAG_OVERLAPPED = 0x40000000;
        public const uint WAIT_OBJECT_0 = 0x00000000;
        public const uint WAIT_TIMEOUT = 0x00000102;
        public const int ERROR_IO_PENDING = 997;
        public const int WM_CLIPBOARDUPDATE = 0x031D;

        [StructLayout(LayoutKind.Sequential)]
        public struct SP_DEVICE_INTERFACE_DATA
        {
            public int cbSize;
            public Guid InterfaceClassGuid;
            public int Flags;
            public IntPtr Reserved;
        }

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        public struct SP_DEVICE_INTERFACE_DETAIL_DATA
        {
            public int cbSize;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 512)]
            public string DevicePath;
        }

        [StructLayout(LayoutKind.Sequential)]
        public struct HIDD_ATTRIBUTES
        {
            public int Size;
            public ushort VendorID;
            public ushort ProductID;
            public ushort VersionNumber;
        }

        [StructLayout(LayoutKind.Sequential)]
        public struct HIDP_CAPS
        {
            public ushort Usage;
            public ushort UsagePage;
            public ushort InputReportByteLength;
            public ushort OutputReportByteLength;
            public ushort FeatureReportByteLength;
            [MarshalAs(UnmanagedType.ByValArray, SizeConst = 17)]
            public ushort[] Reserved;
            public ushort NumberLinkCollectionNodes;
            public ushort NumberInputButtonCaps;
            public ushort NumberInputValueCaps;
            public ushort NumberInputDataIndices;
            public ushort NumberOutputButtonCaps;
            public ushort NumberOutputValueCaps;
            public ushort NumberOutputDataIndices;
            public ushort NumberFeatureButtonCaps;
            public ushort NumberFeatureValueCaps;
            public ushort NumberFeatureDataIndices;
        }

        [StructLayout(LayoutKind.Sequential)]
        public struct OVERLAPPED
        {
            public IntPtr Internal;
            public IntPtr InternalHigh;
            public int Offset;
            public int OffsetHigh;
            public IntPtr hEvent;
        }

        [DllImport("hid.dll")]
        public static extern void HidD_GetHidGuid(out Guid hidGuid);

        [DllImport("hid.dll", SetLastError = true)]
        public static extern bool HidD_GetAttributes(SafeFileHandle hidDeviceObject, ref HIDD_ATTRIBUTES attributes);

        [DllImport("hid.dll", SetLastError = true)]
        public static extern bool HidD_GetPreparsedData(SafeFileHandle hidDeviceObject, out IntPtr preparsedData);

        [DllImport("hid.dll", SetLastError = true)]
        public static extern bool HidD_FreePreparsedData(IntPtr preparsedData);

        [DllImport("hid.dll")]
        public static extern int HidP_GetCaps(IntPtr preparsedData, out HIDP_CAPS capabilities);

        [DllImport("setupapi.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        public static extern IntPtr SetupDiGetClassDevs(
            ref Guid classGuid,
            string enumerator,
            IntPtr hwndParent,
            int flags);

        [DllImport("setupapi.dll", SetLastError = true)]
        public static extern bool SetupDiEnumDeviceInterfaces(
            IntPtr deviceInfoSet,
            IntPtr deviceInfoData,
            ref Guid interfaceClassGuid,
            int memberIndex,
            ref SP_DEVICE_INTERFACE_DATA deviceInterfaceData);

        [DllImport("setupapi.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        public static extern bool SetupDiGetDeviceInterfaceDetail(
            IntPtr deviceInfoSet,
            ref SP_DEVICE_INTERFACE_DATA deviceInterfaceData,
            IntPtr deviceInterfaceDetailData,
            int deviceInterfaceDetailDataSize,
            out int requiredSize,
            IntPtr deviceInfoData);

        [DllImport("setupapi.dll", SetLastError = true)]
        public static extern bool SetupDiDestroyDeviceInfoList(IntPtr deviceInfoSet);

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        public static extern SafeFileHandle CreateFile(
            string fileName,
            uint desiredAccess,
            uint shareMode,
            IntPtr securityAttributes,
            uint creationDisposition,
            uint flagsAndAttributes,
            IntPtr templateFile);

        [DllImport("kernel32.dll", SetLastError = true)]
        public static extern bool ReadFile(
            SafeFileHandle hFile,
            byte[] lpBuffer,
            int nNumberOfBytesToRead,
            out int lpNumberOfBytesRead,
            ref OVERLAPPED lpOverlapped);

        [DllImport("kernel32.dll", SetLastError = true)]
        public static extern bool WriteFile(
            SafeFileHandle hFile,
            byte[] lpBuffer,
            int nNumberOfBytesToWrite,
            out int lpNumberOfBytesWritten,
            ref OVERLAPPED lpOverlapped);

        [DllImport("kernel32.dll", SetLastError = true)]
        public static extern IntPtr CreateEvent(
            IntPtr lpEventAttributes,
            bool bManualReset,
            bool bInitialState,
            string lpName);

        [DllImport("kernel32.dll", SetLastError = true)]
        public static extern bool CloseHandle(IntPtr hObject);

        [DllImport("kernel32.dll", SetLastError = true)]
        public static extern uint WaitForSingleObject(IntPtr hHandle, uint dwMilliseconds);

        [DllImport("kernel32.dll", SetLastError = true)]
        public static extern bool GetOverlappedResult(
            SafeFileHandle hFile,
            ref OVERLAPPED lpOverlapped,
            out int lpNumberOfBytesTransferred,
            bool bWait);

        [DllImport("kernel32.dll", SetLastError = true)]
        public static extern bool CancelIoEx(SafeFileHandle hFile, IntPtr lpOverlapped);

        [DllImport("user32.dll", SetLastError = true)]
        public static extern bool AddClipboardFormatListener(IntPtr hwnd);

        [DllImport("user32.dll", SetLastError = true)]
        public static extern bool RemoveClipboardFormatListener(IntPtr hwnd);

        [DllImport("user32.dll")]
        public static extern bool SetProcessDpiAwarenessContext(IntPtr dpiContext);

        [DllImport("user32.dll")]
        public static extern bool SetProcessDPIAware();
    }

    internal sealed class HidDeviceEndpoint : IDisposable
    {
        public readonly SafeFileHandle Handle;
        public readonly int InputReportLength;
        public readonly int OutputReportLength;
        public readonly string DevicePath;

        private readonly object writeLock = new object();

        public HidDeviceEndpoint(SafeFileHandle handle, int inLen, int outLen, string path)
        {
            Handle = handle;
            InputReportLength = Math.Max(64, inLen);
            OutputReportLength = Math.Max(64, outLen);
            DevicePath = path;
        }

        public static HidDeviceEndpoint OpenCustomCH9329(ushort targetVid, ushort targetPid)
        {
            Guid hidGuid;
            Native.HidD_GetHidGuid(out hidGuid);
            IntPtr infoSet = Native.SetupDiGetClassDevs(
                ref hidGuid,
                null,
                IntPtr.Zero,
                Native.DIGCF_PRESENT | Native.DIGCF_DEVICEINTERFACE);

            if (infoSet == IntPtr.Zero || infoSet == new IntPtr(-1))
                return null;

            string fallbackPath = null;
            int fallbackIn = 65;
            int fallbackOut = 65;

            try
            {
                var ifaceData = new Native.SP_DEVICE_INTERFACE_DATA();
                ifaceData.cbSize = Marshal.SizeOf(typeof(Native.SP_DEVICE_INTERFACE_DATA));

                for (int idx = 0; Native.SetupDiEnumDeviceInterfaces(infoSet, IntPtr.Zero, ref hidGuid, idx, ref ifaceData); idx++)
                {
                    int reqSize;
                    Native.SetupDiGetDeviceInterfaceDetail(infoSet, ref ifaceData, IntPtr.Zero, 0, out reqSize, IntPtr.Zero);
                    if (reqSize <= 0) continue;

                    IntPtr detailPtr = Marshal.AllocHGlobal(Math.Max(reqSize, 1024));
                    try
                    {
                        Marshal.WriteInt32(detailPtr, IntPtr.Size == 8 ? 8 : 6);
                        if (!Native.SetupDiGetDeviceInterfaceDetail(infoSet, ref ifaceData, detailPtr, reqSize, out reqSize, IntPtr.Zero))
                            continue;

                        IntPtr pathPtr = new IntPtr(detailPtr.ToInt64() + 4);
                        string path = Marshal.PtrToStringUni(pathPtr);
                        if (string.IsNullOrEmpty(path)) continue;

                        SafeFileHandle h = Native.CreateFile(
                            path,
                            Native.GENERIC_READ | Native.GENERIC_WRITE,
                            Native.FILE_SHARE_READ | Native.FILE_SHARE_WRITE,
                            IntPtr.Zero,
                            Native.OPEN_EXISTING,
                            Native.FILE_FLAG_OVERLAPPED,
                            IntPtr.Zero);

                        if (h == null || h.IsInvalid)
                            continue;

                        var attrs = new Native.HIDD_ATTRIBUTES();
                        attrs.Size = Marshal.SizeOf(typeof(Native.HIDD_ATTRIBUTES));
                        if (!Native.HidD_GetAttributes(h, ref attrs) || attrs.VendorID != targetVid)
                        {
                            h.Dispose();
                            continue;
                        }

                        IntPtr preparsed;
                        if (!Native.HidD_GetPreparsedData(h, out preparsed))
                        {
                            h.Dispose();
                            continue;
                        }

                        Native.HIDP_CAPS caps;
                        int status;
                        try
                        {
                            status = Native.HidP_GetCaps(preparsed, out caps);
                        }
                        finally
                        {
                            Native.HidD_FreePreparsedData(preparsed);
                        }

                        if (status < 0 || caps.UsagePage < 0xFF00 || caps.OutputReportByteLength < 64)
                        {
                            h.Dispose();
                            continue;
                        }

                        if (attrs.ProductID == targetPid)
                        {
                            return new HidDeviceEndpoint(h, caps.InputReportByteLength, caps.OutputReportByteLength, path);
                        }

                        if (fallbackPath == null)
                        {
                            fallbackPath = path;
                            fallbackIn = caps.InputReportByteLength;
                            fallbackOut = caps.OutputReportByteLength;
                        }
                        h.Dispose();
                    }
                    finally
                    {
                        Marshal.FreeHGlobal(detailPtr);
                    }
                }
            }
            finally
            {
                Native.SetupDiDestroyDeviceInfoList(infoSet);
            }

            if (fallbackPath != null)
            {
                SafeFileHandle h = Native.CreateFile(
                    fallbackPath,
                    Native.GENERIC_READ | Native.GENERIC_WRITE,
                    Native.FILE_SHARE_READ | Native.FILE_SHARE_WRITE,
                    IntPtr.Zero,
                    Native.OPEN_EXISTING,
                    Native.FILE_FLAG_OVERLAPPED,
                    IntPtr.Zero);

                if (h != null && !h.IsInvalid)
                    return new HidDeviceEndpoint(h, fallbackIn, fallbackOut, fallbackPath);
            }

            return null;
        }

        public bool WritePayload(byte[] payload)
        {
            lock (writeLock)
            {
                if (Handle.IsInvalid || Handle.IsClosed) return false;

                byte[] report = new byte[OutputReportLength];
                report[0] = 0x00; // Report ID 0
                int copyLen = Math.Min(payload.Length, OutputReportLength - 1);
                Buffer.BlockCopy(payload, 0, report, 1, copyLen);

                IntPtr evt = Native.CreateEvent(IntPtr.Zero, true, false, null);
                if (evt == IntPtr.Zero) return false;
                try
                {
                    var ov = new Native.OVERLAPPED { hEvent = evt };
                    int written;
                    bool ok = Native.WriteFile(Handle, report, report.Length, out written, ref ov);
                    if (!ok)
                    {
                        int err = Marshal.GetLastWin32Error();
                        if (err != Native.ERROR_IO_PENDING) return false;
                        if (Native.WaitForSingleObject(evt, 1500) != Native.WAIT_OBJECT_0)
                        {
                            Native.CancelIoEx(Handle, IntPtr.Zero);
                            return false;
                        }
                        if (!Native.GetOverlappedResult(Handle, ref ov, out written, false))
                            return false;
                    }
                    return written > 0;
                }
                finally
                {
                    Native.CloseHandle(evt);
                }
            }
        }

        public byte[] ReadReport(int timeoutMs, out bool disconnected)
        {
            disconnected = false;
            if (Handle.IsInvalid || Handle.IsClosed)
            {
                disconnected = true;
                return null;
            }

            byte[] buffer = new byte[InputReportLength];
            IntPtr evt = Native.CreateEvent(IntPtr.Zero, true, false, null);
            if (evt == IntPtr.Zero) return null;

            try
            {
                var ov = new Native.OVERLAPPED { hEvent = evt };
                int read;
                bool ok = Native.ReadFile(Handle, buffer, buffer.Length, out read, ref ov);
                if (!ok)
                {
                    int err = Marshal.GetLastWin32Error();
                    if (err != Native.ERROR_IO_PENDING)
                    {
                        disconnected = true;
                        return null;
                    }
                    uint wait = Native.WaitForSingleObject(evt, (uint)timeoutMs);
                    if (wait == Native.WAIT_TIMEOUT)
                    {
                        Native.CancelIoEx(Handle, IntPtr.Zero);
                        int cancelledRead;
                        Native.GetOverlappedResult(Handle, ref ov, out cancelledRead, true);
                        return null;
                    }
                    if (wait != Native.WAIT_OBJECT_0 || !Native.GetOverlappedResult(Handle, ref ov, out read, false))
                    {
                        disconnected = true;
                        return null;
                    }
                }
                if (read <= 0) return null;
                byte[] res = new byte[read];
                Buffer.BlockCopy(buffer, 0, res, 0, read);
                return res;
            }
            finally
            {
                Native.CloseHandle(evt);
            }
        }

        public void Dispose()
        {
            if (Handle != null && !Handle.IsClosed)
            {
                Native.CancelIoEx(Handle, IntPtr.Zero);
                Handle.Dispose();
            }
        }
    }

    internal enum FrameType : byte
    {
        Hello = 0x01,
        HelloAck = 0x02,
        ClipChunk = 0x10,
        ClipAck = 0x11,
        DisplayTopology = 0x20
    }

    internal sealed class UCHIDFrame
    {
        public const byte Magic0 = 0x55;
        public const byte Magic1 = 0x43;
        public const int HeaderLength = 8;
        public const int MaxPayloadLength = 56;

        public FrameType Type;
        public byte MsgId;
        public byte ChunkIndex;
        public byte ChunkCount;
        public byte[] Payload = new byte[0];

        public byte[] Encode()
        {
            int plen = Math.Min(MaxPayloadLength, Payload.Length);
            byte[] buf = new byte[HeaderLength + plen];
            buf[0] = Magic0;
            buf[1] = Magic1;
            buf[2] = (byte)Type;
            buf[3] = MsgId;
            buf[4] = ChunkIndex;
            buf[5] = ChunkCount;
            buf[6] = (byte)plen;
            if (plen > 0) Buffer.BlockCopy(Payload, 0, buf, HeaderLength, plen);

            int sum = 0;
            for (int i = 0; i < 7; i++) sum += buf[i];
            for (int i = 0; i < plen; i++) sum += buf[HeaderLength + i];
            buf[7] = (byte)(sum & 0xFF);
            return buf;
        }

        public static UCHIDFrame TryDecodeReport(byte[] report)
        {
            if (report == null || report.Length < HeaderLength) return null;

            int offset = -1;
            if (report.Length >= HeaderLength + 1 && report[1] == Magic0 && report[2] == Magic1)
                offset = 1;
            else if (report[0] == Magic0 && report[1] == Magic1)
                offset = 0;
            else
                return null;

            byte typeByte = report[offset + 2];
            if (!Enum.IsDefined(typeof(FrameType), typeByte)) return null;

            int plen = report[offset + 6];
            if (plen > MaxPayloadLength || report.Length < offset + HeaderLength + plen)
                return null;

            int sum = 0;
            for (int i = 0; i < 7; i++) sum += report[offset + i];
            for (int i = 0; i < plen; i++) sum += report[offset + HeaderLength + i];
            if ((byte)(sum & 0xFF) != report[offset + 7])
                return null;

            byte[] payload = new byte[plen];
            if (plen > 0) Buffer.BlockCopy(report, offset + HeaderLength, payload, 0, plen);

            return new UCHIDFrame
            {
                Type = (FrameType)typeByte,
                MsgId = report[offset + 3],
                ChunkIndex = report[offset + 4],
                ChunkCount = report[offset + 5],
                Payload = payload
            };
        }
    }

    internal sealed class ClipboardWatcherWindow : NativeWindow, IDisposable
    {
        public event Action ClipboardUpdated;

        public ClipboardWatcherWindow()
        {
            CreateHandle(new CreateParams());
            Native.AddClipboardFormatListener(Handle);
        }

        protected override void WndProc(ref Message m)
        {
            if (m.Msg == Native.WM_CLIPBOARDUPDATE)
            {
                var handler = ClipboardUpdated;
                if (handler != null) handler();
            }
            base.WndProc(ref m);
        }

        public void Dispose()
        {
            if (Handle != IntPtr.Zero)
            {
                Native.RemoveClipboardFormatListener(Handle);
                DestroyHandle();
            }
        }
    }

    public sealed class BridgeApplication : ApplicationContext
    {
        private const int MaxClipboardBytes = 12000;

        private readonly ushort vid;
        private readonly ushort pid;
        private readonly bool verbose;
        private readonly NotifyIcon trayIcon;
        private readonly ToolStripMenuItem statusMenuItem;
        private readonly ClipboardWatcherWindow watcher;
        private readonly SynchronizationContext uiContext;

        private readonly object endpointLock = new object();
        private HidDeviceEndpoint endpoint;
        private readonly Queue<string> sendQueue = new Queue<string>();
        private readonly object queueLock = new object();
        private readonly AutoResetEvent sendSignal = new AutoResetEvent(false);

        private volatile bool stopping = false;
        private volatile bool macSeen = false;
        private byte nextMsgId = 1;
        private string lastFromMac = null;

        private int? pendingMsgId;
        private byte pendingCount;
        private readonly Dictionary<byte, byte[]> pendingChunks = new Dictionary<byte, byte[]>();

        public BridgeApplication(ushort vid, ushort pid, bool verbose)
        {
            this.vid = vid;
            this.pid = pid;
            this.verbose = verbose;
            this.uiContext = SynchronizationContext.Current ?? new WindowsFormsSynchronizationContext();

            statusMenuItem = new ToolStripMenuItem("Searching for CH9329 Custom HID...") { Enabled = false };
            var pingItem = new ToolStripMenuItem("Ping Mac over CH9329 HID", null, delegate { SendHello(false); });
            var syncMonitorsItem = new ToolStripMenuItem("Sync Monitors to Mac", null, delegate { SendDisplayTopology(); });
            var reconnectItem = new ToolStripMenuItem("Reconnect HID Device", null, delegate { ForceReconnect(); });
            var exitItem = new ToolStripMenuItem("Exit", null, delegate { ExitApp(); });

            var menu = new ContextMenuStrip();
            menu.Items.Add(statusMenuItem);
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add(pingItem);
            menu.Items.Add(syncMonitorsItem);
            menu.Items.Add(reconnectItem);
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add(exitItem);

            trayIcon = new NotifyIcon
            {
                Icon = SystemIcons.Application,
                Text = "Universal Control KVM HID Helper",
                ContextMenuStrip = menu,
                Visible = true
            };

            watcher = new ClipboardWatcherWindow();
            watcher.ClipboardUpdated += OnWindowsClipboardChanged;
            SystemEvents.DisplaySettingsChanged += OnDisplaySettingsChanged;

            var ioThread = new Thread(HidReaderLoop) { IsBackground = true, Name = "CH9329-HID-Reader" };
            var txThread = new Thread(HidSenderLoop) { IsBackground = true, Name = "CH9329-HID-Sender" };
            ioThread.Start();
            txThread.Start();
        }

        public static void EnablePerMonitorDpiAwareness()
        {
            try
            {
                // DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2 = -4
                if (Native.SetProcessDpiAwarenessContext(new IntPtr(-4))) return;
            }
            catch {}
            try { Native.SetProcessDPIAware(); } catch {}
        }

        private void Log(string msg)
        {
            if (verbose) Console.WriteLine("[" + DateTime.Now.ToString("HH:mm:ss") + "] " + msg);
        }

        private void UpdateStatus(string text)
        {
            uiContext.Post(delegate
            {
                statusMenuItem.Text = text;
                trayIcon.Text = text.Length > 63 ? text.Substring(0, 63) : text;
            }, null);
        }

        private void ForceReconnect()
        {
            lock (endpointLock)
            {
                if (endpoint != null)
                {
                    endpoint.Dispose();
                    endpoint = null;
                }
                macSeen = false;
            }
            UpdateStatus("Reconnecting CH9329 Custom HID...");
        }

        private void OnDisplaySettingsChanged(object sender, EventArgs e)
        {
            Log("Display settings changed -> syncing monitor topology to Mac");
            SendDisplayTopology();
        }

        private string BuildDisplayTopologyString()
        {
            var v = SystemInformation.VirtualScreen;
            var screens = Screen.AllScreens;
            if (screens == null || screens.Length == 0 || v.Width <= 0 || v.Height <= 0)
            {
                return string.Format("1920x1080|0,0,1920,1080,1");
            }
            var parts = new List<string>(screens.Length);
            foreach (var s in screens)
            {
                int nx = s.Bounds.X - v.X;
                int ny = s.Bounds.Y - v.Y;
                parts.Add(string.Format("{0},{1},{2},{3},{4}",
                    nx, ny, s.Bounds.Width, s.Bounds.Height, s.Primary ? 1 : 0));
            }
            return string.Format("{0}x{1}|{2}", v.Width, v.Height, string.Join(";", parts));
        }

        private void SendDisplayTopology()
        {
            HidDeviceEndpoint ep;
            lock (endpointLock) { ep = endpoint; }
            if (ep == null) return;

            string compact = BuildDisplayTopologyString();
            byte[] utf8 = Encoding.UTF8.GetBytes(compact);
            int total = Math.Max(1, (utf8.Length + UCHIDFrame.MaxPayloadLength - 1) / UCHIDFrame.MaxPayloadLength);
            byte safeTotal = (byte)Math.Min(255, total);
            byte msgId = nextMsgId;
            nextMsgId = (nextMsgId == 255) ? (byte)1 : (byte)(nextMsgId + 1);

            Log("Sending display topology -> Mac: " + compact);
            for (int i = 0; i < safeTotal && !stopping; i++)
            {
                int start = i * UCHIDFrame.MaxPayloadLength;
                int len = Math.Min(UCHIDFrame.MaxPayloadLength, utf8.Length - start);
                byte[] part = new byte[len];
                if (len > 0) Buffer.BlockCopy(utf8, start, part, 0, len);

                var frame = new UCHIDFrame
                {
                    Type = FrameType.DisplayTopology,
                    MsgId = msgId,
                    ChunkIndex = (byte)i,
                    ChunkCount = safeTotal,
                    Payload = part
                };
                if (!ep.WritePayload(frame.Encode())) break;
                if (i + 1 < safeTotal) Thread.Sleep(80);
            }
        }

        private void SendHello(bool ack)
        {
            HidDeviceEndpoint ep;
            lock (endpointLock) { ep = endpoint; }
            if (ep == null) return;

            var v = SystemInformation.VirtualScreen;
            int count = Screen.AllScreens != null ? Screen.AllScreens.Length : 1;
            string info = string.Format("win-{0}m-{1}x{2}", count, v.Width, v.Height);
            byte[] payload = Encoding.UTF8.GetBytes(info);
            var frame = new UCHIDFrame
            {
                Type = ack ? FrameType.HelloAck : FrameType.Hello,
                MsgId = 1,
                ChunkIndex = 0,
                ChunkCount = 1,
                Payload = payload
            };
            ep.WritePayload(frame.Encode());
            Log(ack ? "Sent HelloAck -> Mac" : "Sent Hello -> Mac");
        }

        private void HidReaderLoop()
        {
            while (!stopping)
            {
                HidDeviceEndpoint current;
                lock (endpointLock) { current = endpoint; }

                if (current == null)
                {
                    current = HidDeviceEndpoint.OpenCustomCH9329(vid, pid);
                    if (current != null)
                    {
                        lock (endpointLock) { endpoint = current; }
                        UpdateStatus("CH9329 Custom HID open (waiting Mac)");
                        Log("Opened Custom HID: " + current.DevicePath);
                        SendHello(false);
                        Thread.Sleep(60);
                        SendDisplayTopology();
                    }
                    else
                    {
                        UpdateStatus("Waiting for CH9329 Custom HID (Mode 0)");
                        Thread.Sleep(2000);
                        continue;
                    }
                }

                bool disconnected;
                byte[] report = current.ReadReport(250, out disconnected);
                if (disconnected)
                {
                    Log("Custom HID disconnected.");
                    ForceReconnect();
                    Thread.Sleep(1000);
                    continue;
                }

                if (report == null) continue;
                var frame = UCHIDFrame.TryDecodeReport(report);
                if (frame == null) continue;

                HandleIncomingFrame(frame);
            }
        }

        private void HandleIncomingFrame(UCHIDFrame frame)
        {
            switch (frame.Type)
            {
                case FrameType.Hello:
                    macSeen = true;
                    UpdateStatus("2-Way CH9329 HID Connected");
                    SendHello(true);
                    Thread.Sleep(60);
                    SendDisplayTopology();
                    break;

                case FrameType.HelloAck:
                    macSeen = true;
                    UpdateStatus("2-Way CH9329 HID Connected");
                    SendDisplayTopology();
                    break;

                case FrameType.ClipAck:
                    Log("Mac acknowledged clipboard msgId=" + frame.MsgId);
                    break;

                case FrameType.ClipChunk:
                    macSeen = true;
                    if (frame.ChunkCount == 0 || frame.ChunkIndex >= frame.ChunkCount) break;
                    if (pendingMsgId != frame.MsgId || pendingCount != frame.ChunkCount)
                    {
                        pendingMsgId = frame.MsgId;
                        pendingCount = frame.ChunkCount;
                        pendingChunks.Clear();
                    }
                    pendingChunks[frame.ChunkIndex] = frame.Payload;

                    if (pendingChunks.Count == pendingCount)
                    {
                        using (var ms = new MemoryStream())
                        {
                            for (byte i = 0; i < pendingCount; i++)
                            {
                                byte[] part;
                                if (!pendingChunks.TryGetValue(i, out part)) return;
                                ms.Write(part, 0, part.Length);
                            }
                            string text = Encoding.UTF8.GetString(ms.ToArray());
                            pendingMsgId = null;
                            pendingCount = 0;
                            pendingChunks.Clear();

                            byte msgId = frame.MsgId;
                            uiContext.Post(delegate
                            {
                                SetWindowsClipboardSafely(text);
                                SendClipAck(msgId);
                                UpdateStatus("2-Way CH9329 HID Connected");
                            }, null);
                        }
                    }
                    break;
            }
        }

        private void SendClipAck(byte msgId)
        {
            HidDeviceEndpoint ep;
            lock (endpointLock) { ep = endpoint; }
            if (ep == null) return;
            var ack = new UCHIDFrame { Type = FrameType.ClipAck, MsgId = msgId, ChunkIndex = 0, ChunkCount = 1 };
            ep.WritePayload(ack.Encode());
        }

        private void SetWindowsClipboardSafely(string text)
        {
            if (string.IsNullOrEmpty(text)) return;
            lastFromMac = text;
            for (int attempt = 0; attempt < 5; attempt++)
            {
                try
                {
                    Clipboard.SetText(text, TextDataFormat.UnicodeText);
                    Log("Applied Mac clipboard (" + text.Length + " chars)");
                    return;
                }
                catch
                {
                    Thread.Sleep(25);
                }
            }
        }

        private void OnWindowsClipboardChanged()
        {
            string text = null;
            for (int attempt = 0; attempt < 4; attempt++)
            {
                try
                {
                    if (Clipboard.ContainsText())
                        text = Clipboard.GetText(TextDataFormat.UnicodeText);
                    break;
                }
                catch
                {
                    Thread.Sleep(20);
                }
            }

            if (string.IsNullOrEmpty(text)) return;
            if (text == lastFromMac) return;
            lastFromMac = null;

            lock (queueLock)
            {
                sendQueue.Clear(); // Send latest copy only
                sendQueue.Enqueue(text);
            }
            sendSignal.Set();
        }

        private void HidSenderLoop()
        {
            while (!stopping)
            {
                sendSignal.WaitOne(500);
                if (stopping) break;

                string text = null;
                lock (queueLock)
                {
                    if (sendQueue.Count > 0) text = sendQueue.Dequeue();
                }
                if (string.IsNullOrEmpty(text)) continue;

                HidDeviceEndpoint ep;
                lock (endpointLock) { ep = endpoint; }
                if (ep == null) continue;

                byte[] utf8 = ClampUtf8(text, MaxClipboardBytes);
                int total = (utf8.Length + UCHIDFrame.MaxPayloadLength - 1) / UCHIDFrame.MaxPayloadLength;
                if (total <= 0) total = 1;
                byte safeTotal = (byte)Math.Min(255, total);
                byte msgId = nextMsgId;
                nextMsgId = (nextMsgId == 255) ? (byte)1 : (byte)(nextMsgId + 1);

                Log("Sending Windows clipboard to Mac (" + utf8.Length + " bytes, " + safeTotal + " chunks)");
                for (int i = 0; i < safeTotal && !stopping; i++)
                {
                    int start = i * UCHIDFrame.MaxPayloadLength;
                    int len = Math.Min(UCHIDFrame.MaxPayloadLength, utf8.Length - start);
                    byte[] part = new byte[len];
                    if (len > 0) Buffer.BlockCopy(utf8, start, part, 0, len);

                    var frame = new UCHIDFrame
                    {
                        Type = FrameType.ClipChunk,
                        MsgId = msgId,
                        ChunkIndex = (byte)i,
                        ChunkCount = safeTotal,
                        Payload = part
                    };
                    if (!ep.WritePayload(frame.Encode()))
                        break;

                    if (i + 1 < safeTotal)
                        Thread.Sleep(80);
                }
            }
        }

        private static byte[] ClampUtf8(string text, int maxBytes)
        {
            byte[] raw = Encoding.UTF8.GetBytes(text);
            if (raw.Length <= maxBytes) return raw;
            int end = maxBytes;
            while (end > 0 && (raw[end] & 0xC0) == 0x80) end--;
            byte[] sliced = new byte[end];
            Buffer.BlockCopy(raw, 0, sliced, 0, end);
            return sliced;
        }

        private void ExitApp()
        {
            stopping = true;
            sendSignal.Set();
            SystemEvents.DisplaySettingsChanged -= OnDisplaySettingsChanged;
            watcher.Dispose();
            lock (endpointLock)
            {
                if (endpoint != null)
                {
                    endpoint.Dispose();
                    endpoint = null;
                }
            }
            trayIcon.Visible = false;
            trayIcon.Dispose();
            Application.ExitThread();
        }
    }
}
'@

$createdNew = $false
$mutex = New-Object System.Threading.Mutex($true, "Local\UniversalControlKVM_HIDHelper", [ref]$createdNew)
if (-not $createdNew) {
    Write-Host "Universal Control KVM HID Helper is already running."
    exit 0
}

try {
    [UniversalControlKVMHelper.BridgeApplication]::EnablePerMonitorDpiAwareness()
    $app = New-Object UniversalControlKVMHelper.BridgeApplication([uint16]$Vid, [uint16]$Pid, [bool]$VerboseLog)
    [System.Windows.Forms.Application]::Run($app)
} finally {
    $mutex.ReleaseMutex() | Out-Null
    $mutex.Dispose()
}
