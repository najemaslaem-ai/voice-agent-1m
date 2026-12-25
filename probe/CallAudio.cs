// Minimal Core Audio access for the call-audio probe.
// Written in C# 5 on purpose: Windows PowerShell 5.1 compiles it with the
// in-box compiler, so nothing has to be installed.
// Audio samples are only measured in memory. Nothing is written to disk.
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Threading;

namespace CallProbe
{
    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
    internal class MMDeviceEnumeratorCom { }

    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    internal interface IMMDeviceEnumerator
    {
        [PreserveSig] int EnumAudioEndpoints(int dataFlow, int stateMask, out IMMDeviceCollection devices);
        [PreserveSig] int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice device);
        [PreserveSig] int GetDevice([MarshalAs(UnmanagedType.LPWStr)] string id, out IMMDevice device);
    }

    [ComImport, Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    internal interface IMMDeviceCollection
    {
        [PreserveSig] int GetCount(out int count);
        [PreserveSig] int Item(int index, out IMMDevice device);
    }

    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    internal interface IMMDevice
    {
        [PreserveSig] int Activate(ref Guid iid, int clsCtx, IntPtr activationParams, [MarshalAs(UnmanagedType.IUnknown)] out object instance);
        [PreserveSig] int OpenPropertyStore(int access, out IPropertyStore store);
        [PreserveSig] int GetId([MarshalAs(UnmanagedType.LPWStr)] out string id);
        [PreserveSig] int GetState(out int state);
    }

    [ComImport, Guid("1BE09788-6894-4089-8586-9A2A6C265AC5"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    internal interface IMMEndpoint
    {
        [PreserveSig] int GetDataFlow(out int dataFlow);
    }

    [StructLayout(LayoutKind.Sequential)]
    internal struct PropertyKey { public Guid FormatId; public int PropertyId; }

    [StructLayout(LayoutKind.Sequential)]
    internal struct PropVariant { public ushort Type; public ushort R1; public ushort R2; public ushort R3; public IntPtr Value; public IntPtr Value2; }

    [ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    internal interface IPropertyStore
    {
        [PreserveSig] int GetCount(out int count);
        [PreserveSig] int GetAt(int index, out PropertyKey key);
        [PreserveSig] int GetValue(ref PropertyKey key, out PropVariant value);
    }

    [ComImport, Guid("C02216F6-8C67-4B5B-9D00-D008E73E0064"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    internal interface IAudioMeterInformation
    {
        [PreserveSig] int GetPeakValue(out float peak);
    }

    [ComImport, Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    internal interface IAudioEndpointVolume
    {
        [PreserveSig] int RegisterControlChangeNotify(IntPtr notify);
        [PreserveSig] int UnregisterControlChangeNotify(IntPtr notify);
        [PreserveSig] int GetChannelCount(out int count);
        [PreserveSig] int SetMasterVolumeLevel(float db, ref Guid context);
        [PreserveSig] int SetMasterVolumeLevelScalar(float level, ref Guid context);
        [PreserveSig] int GetMasterVolumeLevel(out float db);
        [PreserveSig] int GetMasterVolumeLevelScalar(out float level);
        [PreserveSig] int SetChannelVolumeLevel(int channel, float db, ref Guid context);
        [PreserveSig] int SetChannelVolumeLevelScalar(int channel, float level, ref Guid context);
        [PreserveSig] int GetChannelVolumeLevel(int channel, out float db);
        [PreserveSig] int GetChannelVolumeLevelScalar(int channel, out float level);
        [PreserveSig] int SetMute(int mute, ref Guid context);
        [PreserveSig] int GetMute(out int mute);
    }

    [ComImport, Guid("77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    internal interface IAudioSessionManager2
    {
        [PreserveSig] int GetAudioSessionControl(IntPtr sessionId, int flags, out IntPtr control);
        [PreserveSig] int GetSimpleAudioVolume(IntPtr sessionId, int flags, out IntPtr volume);
        [PreserveSig] int GetSessionEnumerator(out IAudioSessionEnumerator sessions);
    }

    [ComImport, Guid("E2F5BB11-0570-40CA-ACDD-3AA01277DEE8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    internal interface IAudioSessionEnumerator
    {
        [PreserveSig] int GetCount(out int count);
        [PreserveSig] int GetSession(int index, [MarshalAs(UnmanagedType.IUnknown)] out object session);
    }

    [ComImport, Guid("BFB7FF88-7239-4FC9-8FA2-07C950BE9C6D"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    internal interface IAudioSessionControl2
    {
        [PreserveSig] int GetState(out int state);
        [PreserveSig] int GetDisplayName(out IntPtr name);
        [PreserveSig] int SetDisplayName(IntPtr name, IntPtr context);
        [PreserveSig] int GetIconPath(out IntPtr path);
        [PreserveSig] int SetIconPath(IntPtr path, IntPtr context);
        [PreserveSig] int GetGroupingParam(out Guid id);
        [PreserveSig] int SetGroupingParam(IntPtr id, IntPtr context);
        [PreserveSig] int RegisterAudioSessionNotification(IntPtr client);
        [PreserveSig] int UnregisterAudioSessionNotification(IntPtr client);
        [PreserveSig] int GetSessionIdentifier(out IntPtr id);
        [PreserveSig] int GetSessionInstanceIdentifier(out IntPtr id);
        [PreserveSig] int GetProcessId(out int pid);
    }

    [StructLayout(LayoutKind.Sequential, Pack = 2)]
    internal struct WaveFormat
    {
        public ushort Tag; public ushort Channels; public uint Rate; public uint BytesPerSecond;
        public ushort BlockAlign; public ushort Bits; public ushort ExtraSize;
    }

    [ComImport, Guid("1CB9AD4C-DBFA-4C32-B178-C2F568A703B2"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    internal interface IAudioClient
    {
        [PreserveSig] int Initialize(int shareMode, uint flags, long bufferDuration, long periodicity, ref WaveFormat format, IntPtr sessionGuid);
        [PreserveSig] int GetBufferSize(out uint frames);
        [PreserveSig] int GetStreamLatency(out long latency);
        [PreserveSig] int GetCurrentPadding(out uint frames);
        [PreserveSig] int IsFormatSupported(int shareMode, IntPtr format, out IntPtr closest);
        [PreserveSig] int GetMixFormat(out IntPtr format);
        [PreserveSig] int GetDevicePeriod(out long defaultPeriod, out long minimumPeriod);
        [PreserveSig] int Start();
        [PreserveSig] int Stop();
        [PreserveSig] int Reset();
        [PreserveSig] int SetEventHandle(IntPtr handle);
        [PreserveSig] int GetService(ref Guid iid, [MarshalAs(UnmanagedType.IUnknown)] out object service);
    }

    [ComImport, Guid("F294ACFC-3146-4483-A7BF-ADDCA7C260E2"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    internal interface IAudioRenderClient
    {
        [PreserveSig] int GetBuffer(uint frames, out IntPtr data);
        [PreserveSig] int ReleaseBuffer(uint frames, uint flags);
    }

    [ComImport, Guid("C8ADBD64-E71E-48A0-A4DE-185C395CD317"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    internal interface IAudioCaptureClient
    {
        [PreserveSig] int GetBuffer(out IntPtr data, out uint frames, out uint flags, out ulong devicePosition, out ulong qpcPosition);
        [PreserveSig] int ReleaseBuffer(uint frames);
        [PreserveSig] int GetNextPacketSize(out uint frames);
    }

    public class EndpointInfo
    {
        public string Id; public string Flow; public string State; public string Name;
        public double Volume; public bool Muted; public double Peak; public string Format;
        public string Problem;
        public int[] ActiveSessionPids;
    }

    public static class Devices
    {
        internal static readonly Guid IidMeter = new Guid("C02216F6-8C67-4B5B-9D00-D008E73E0064");
        internal static readonly Guid IidVolume = new Guid("5CDF2C82-841E-4546-9722-0CF74078229A");
        internal static readonly Guid IidSessions = new Guid("77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F");
        internal static readonly Guid IidClient = new Guid("1CB9AD4C-DBFA-4C32-B178-C2F568A703B2");
        internal static readonly Guid IidRender = new Guid("F294ACFC-3146-4483-A7BF-ADDCA7C260E2");
        internal static readonly Guid IidCapture = new Guid("C8ADBD64-E71E-48A0-A4DE-185C395CD317");

        internal static IMMDeviceEnumerator Enumerator() { return (IMMDeviceEnumerator)(object)new MMDeviceEnumeratorCom(); }

        internal static void Check(int hr, string what)
        {
            if (hr >= 0) return;
            string hint = "";
            if (hr == unchecked((int)0x88890004)) hint = " (the call audio device disappeared)";
            if (hr == unchecked((int)0x8889000A)) hint = " (device is held exclusively by another program)";
            if (hr == unchecked((int)0x80070005)) hint = " (access denied: check Settings > Privacy > Microphone > desktop apps)";
            throw new InvalidOperationException(what + " failed: 0x" + hr.ToString("X8") + hint);
        }

        internal static object Activate(IMMDevice device, Guid iid, string what)
        {
            object instance;
            Check(device.Activate(ref iid, 23, IntPtr.Zero, out instance), what);
            return instance;
        }

        internal static IMMDevice Open(string id)
        {
            IMMDevice device;
            Check(Enumerator().GetDevice(id, out device), "Open audio device");
            return device;
        }

        public static string StateName(int state)
        {
            switch (state) { case 1: return "Active"; case 2: return "Disabled"; case 4: return "NotPresent"; case 8: return "Unplugged"; }
            return "Unknown" + state;
        }

        // Endpoints Windows is willing to list. The phone-call endpoints may be missing here.
        public static string[] ListIds()
        {
            IMMDeviceCollection all; int count;
            Check(Enumerator().EnumAudioEndpoints(2, 15, out all), "List audio devices");
            Check(all.GetCount(out count), "Count audio devices");
            List<string> ids = new List<string>();
            for (int i = 0; i < count; i++)
            {
                IMMDevice device; string id;
                if (all.Item(i, out device) >= 0 && device.GetId(out id) >= 0) ids.Add(id);
            }
            return ids.ToArray();
        }

        // flow: 0 playback, 1 recording. role: 0 default, 2 default communications.
        public static string DefaultId(int flow, int role)
        {
            IMMDevice device; string id;
            if (Enumerator().GetDefaultAudioEndpoint(flow, role, out device) < 0 || device == null) return null;
            return device.GetId(out id) >= 0 ? id : null;
        }

        public static string StateOf(string id)
        {
            IMMDevice device; int state;
            if (Enumerator().GetDevice(id, out device) < 0 || device == null) return "Missing";
            return device.GetState(out state) >= 0 ? StateName(state) : "Unknown";
        }

        // Read-only. Does not open an audio stream.
        public static EndpointInfo Describe(string id)
        {
            EndpointInfo info = new EndpointInfo();
            info.Id = id; info.Volume = -1; info.Peak = -1; info.ActiveSessionPids = new int[0];
            info.State = "Missing"; info.Flow = "?"; info.Name = "?"; info.Format = "?";
            try
            {
                IMMDevice device = Open(id);
                int state, flow;
                Check(device.GetState(out state), "Read state");
                info.State = StateName(state);
                Check(((IMMEndpoint)device).GetDataFlow(out flow), "Read direction");
                info.Flow = flow == 0 ? "Playback" : "Recording";
                info.Name = ReadName(device);
                if (state != 1) return info;

                float f; int muted;
                IAudioEndpointVolume volume = (IAudioEndpointVolume)Activate(device, IidVolume, "Read volume");
                if (volume.GetMasterVolumeLevelScalar(out f) >= 0) info.Volume = f;
                if (volume.GetMute(out muted) >= 0) info.Muted = muted != 0;
                IAudioMeterInformation meter = (IAudioMeterInformation)Activate(device, IidMeter, "Read meter");
                if (meter.GetPeakValue(out f) >= 0) info.Peak = f;
                info.Format = ReadFormat(device);
                info.ActiveSessionPids = ReadSessions(device);
            }
            catch (Exception e) { info.Problem = e.Message; }
            return info;
        }

        private static string ReadName(IMMDevice device)
        {
            IPropertyStore store;
            if (device.OpenPropertyStore(0, out store) < 0) return "?";
            PropertyKey key = new PropertyKey();
            key.FormatId = new Guid("A45C254E-DF1C-4EFD-8020-67D146A850E0"); key.PropertyId = 14;
            PropVariant value;
            if (store.GetValue(ref key, out value) < 0 || value.Type != 31) return "?";
            string name = Marshal.PtrToStringUni(value.Value);
            Marshal.FreeCoTaskMem(value.Value);
            return name;
        }

        private static string ReadFormat(IMMDevice device)
        {
            IntPtr raw;
            IAudioClient client = (IAudioClient)Activate(device, IidClient, "Read format");
            if (client.GetMixFormat(out raw) < 0) return "?";
            WaveFormat format = (WaveFormat)Marshal.PtrToStructure(raw, typeof(WaveFormat));
            Marshal.FreeCoTaskMem(raw);
            return format.Rate + " Hz / " + format.Channels + " ch";
        }

        private static int[] ReadSessions(IMMDevice device)
        {
            List<int> pids = new List<int>();
            IAudioSessionEnumerator sessions; int count;
            IAudioSessionManager2 manager = (IAudioSessionManager2)Activate(device, IidSessions, "Read sessions");
            if (manager.GetSessionEnumerator(out sessions) < 0 || sessions.GetCount(out count) < 0) return pids.ToArray();
            for (int i = 0; i < count; i++)
            {
                object raw; int state, pid;
                if (sessions.GetSession(i, out raw) < 0) continue;
                IAudioSessionControl2 session = raw as IAudioSessionControl2;
                if (session == null || session.GetState(out state) < 0 || state != 1) continue;
                if (session.GetProcessId(out pid) >= 0 && !pids.Contains(pid)) pids.Add(pid);
            }
            return pids.ToArray();
        }
    }

    public static class Signal
    {
        public const int Rate = 16000;

        public static double ToDb(double rms) { return rms <= 0.00001 ? -100.0 : 20.0 * Math.Log10(rms); }

        public static double Rms(byte[] pcm)
        {
            int n = pcm.Length / 2; if (n == 0) return 0;
            double sum = 0;
            for (int i = 0; i < n; i++) { double v = BitConverter.ToInt16(pcm, i * 2) / 32768.0; sum += v * v; }
            return Math.Sqrt(sum / n);
        }

        // Fallback when no speech voice is installed: digit N becomes N short beeps.
        public static byte[] Beeps(int[] digits)
        {
            List<byte> pcm = new List<byte>();
            foreach (int digit in digits)
            {
                for (int b = 0; b < digit; b++) { Tone(pcm, 0.16, 0.25); Tone(pcm, 0.16, 0); }
                Tone(pcm, 0.9, 0);
            }
            return pcm.ToArray();
        }

        private static void Tone(List<byte> pcm, double seconds, double amplitude)
        {
            int n = (int)(seconds * Rate);
            for (int i = 0; i < n; i++)
            {
                short v = (short)(amplitude * 32767 * Math.Sin(2 * Math.PI * 700 * i / Rate));
                pcm.Add((byte)(v & 0xFF)); pcm.Add((byte)((v >> 8) & 0xFF));
            }
        }
    }

    // One stream on one explicitly named device. It never falls back to another device:
    // any error, state change or timeout ends it.
    public sealed class CallStream : IDisposable
    {
        private const uint Flags = 0x80000000 | 0x08000000 | 0x00080000; // convert PCM, default quality, no persist
        private const int HardLimitMs = 30000;
        private readonly string id; private readonly byte[] pcm; private readonly ManualResetEvent stop = new ManualResetEvent(false);
        private readonly Thread worker; private readonly object gate = new object();
        private double sumSquares; private long samples; private volatile bool finished;
        private volatile string error; private long total;

        private CallStream(string deviceId, byte[] playPcm)
        {
            id = deviceId; pcm = playPcm;
            worker = new Thread(Run); worker.IsBackground = true; worker.SetApartmentState(ApartmentState.MTA);
            worker.Start();
        }

        public static CallStream Play(string deviceId, byte[] pcm16kMono) { return new CallStream(deviceId, pcm16kMono); }
        public static CallStream Listen(string deviceId) { return new CallStream(deviceId, null); }

        public bool Finished { get { return finished; } }
        public string Error { get { return error; } }
        public long TotalFrames { get { return Interlocked.Read(ref total); } }

        // Level since the previous call, in dBFS. Returns -200 when no audio arrived at all.
        public double TakeLevelDb()
        {
            lock (gate)
            {
                double db = samples == 0 ? -200 : Signal.ToDb(Math.Sqrt(sumSquares / samples));
                sumSquares = 0; samples = 0; return db;
            }
        }

        public void Dispose() { stop.Set(); worker.Join(3000); }

        private void Run()
        {
            IAudioClient client = null;
            try
            {
                int flow;
                IMMDevice device = Devices.Open(id);
                Devices.Check(((IMMEndpoint)device).GetDataFlow(out flow), "Read direction");
                if (flow != (pcm != null ? 0 : 1)) throw new InvalidOperationException("Wrong device direction.");
                EnsureActive(device);
                client = (IAudioClient)Devices.Activate(device, Devices.IidClient, "Open stream");
                WaveFormat format = new WaveFormat();
                format.Tag = 1; format.Channels = 1; format.Rate = Signal.Rate; format.Bits = 16;
                format.BlockAlign = 2; format.BytesPerSecond = Signal.Rate * 2;
                Devices.Check(client.Initialize(0, Flags, 2000000, 0, ref format, IntPtr.Zero), "Initialize stream");
                if (pcm != null) RunPlay(device, client); else RunListen(device, client);
            }
            catch (Exception e) { error = e.Message; }
            finally { if (client != null) client.Stop(); finished = true; }
        }

        private static void EnsureActive(IMMDevice device)
        {
            int state;
            Devices.Check(device.GetState(out state), "Read state");
            if (state != 1) throw new InvalidOperationException("The call audio device is no longer active.");
        }

        private void RunPlay(IMMDevice device, IAudioClient client)
        {
            object raw; uint capacity, padding; Guid iid = Devices.IidRender;
            Devices.Check(client.GetService(ref iid, out raw), "Open playback");
            IAudioRenderClient writer = (IAudioRenderClient)raw;
            Devices.Check(client.GetBufferSize(out capacity), "Read buffer size");
            Devices.Check(client.Start(), "Start playback");
            int offset = 0; int started = Environment.TickCount;
            while (!stop.WaitOne(20))
            {
                if (unchecked(Environment.TickCount - started) > HardLimitMs) throw new InvalidOperationException("Time limit reached.");
                EnsureActive(device);
                Devices.Check(client.GetCurrentPadding(out padding), "Read buffer");
                if (offset >= pcm.Length) { if (padding == 0) return; continue; }
                uint frames = Math.Min(capacity - padding, (uint)((pcm.Length - offset) / 2));
                if (frames == 0) { if (pcm.Length - offset < 2) offset = pcm.Length; continue; }
                IntPtr data;
                Devices.Check(writer.GetBuffer(frames, out data), "Write audio");
                Marshal.Copy(pcm, offset, data, (int)frames * 2);
                Devices.Check(writer.ReleaseBuffer(frames, 0), "Write audio");
                offset += (int)frames * 2; Interlocked.Add(ref total, frames);
            }
        }

        private void RunListen(IMMDevice device, IAudioClient client)
        {
            object raw; Guid iid = Devices.IidCapture;
            Devices.Check(client.GetService(ref iid, out raw), "Open recording device");
            IAudioCaptureClient reader = (IAudioCaptureClient)raw;
            Devices.Check(client.Start(), "Start listening");
            int started = Environment.TickCount;
            while (!stop.WaitOne(10))
            {
                if (unchecked(Environment.TickCount - started) > HardLimitMs) throw new InvalidOperationException("Time limit reached.");
                EnsureActive(device);
                uint packet;
                Devices.Check(reader.GetNextPacketSize(out packet), "Read audio");
                while (packet != 0)
                {
                    IntPtr data; uint frames, flags; ulong a, b;
                    Devices.Check(reader.GetBuffer(out data, out frames, out flags, out a, out b), "Read audio");
                    double sum = 0;
                    if ((flags & 2) == 0)
                        for (int i = 0; i < (int)frames; i++) { double v = Marshal.ReadInt16(data, i * 2) / 32768.0; sum += v * v; }
                    Devices.Check(reader.ReleaseBuffer(frames), "Read audio");
                    lock (gate) { sumSquares += sum; samples += frames; }
                    Interlocked.Add(ref total, frames);
                    Devices.Check(reader.GetNextPacketSize(out packet), "Read audio");
                }
            }
        }
    }
}
