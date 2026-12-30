using System;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;

// One request per process. The key travels through redirected pipes only.
internal static class RabidoraKeys
{
    const uint Generic = 1, Session = 1, LocalMachine = 2;
    const int NotFound = 1168;

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct Credential
    {
        public uint Flags, Type;
        public string TargetName, Comment;
        public System.Runtime.InteropServices.ComTypes.FILETIME LastWritten;
        public uint BlobSize;
        public IntPtr Blob;
        public uint Persist, AttributeCount;
        public IntPtr Attributes;
        public string TargetAlias, UserName;
    }

    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool CredRead(string target, uint type, uint flags, out IntPtr ptr);
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool CredWrite(ref Credential credential, uint flags);
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool CredDelete(string target, uint type, uint flags);
    [DllImport("advapi32.dll")]
    static extern void CredFree(IntPtr ptr);

    static bool Valid(string key, string model)
    {
        return key != null && Regex.IsMatch(key, @"\A[!-~]{1,512}\z")
            && model != null && Regex.IsMatch(model, @"\A[a-zA-Z0-9._/:@~-]{0,120}\z");
    }

    static string Request(string[] args)
    {
        if (args.Length != 2 || !Regex.IsMatch(args[1],
            @"\A(?:test-[0-9a-f]{16}/)?(?:mcp|elevenlabs|(?:openrouter|gemini)/[01])\z")) return "error";
        string target = "Rabidora/" + args[1];
        bool gameSession = target.EndsWith("/mcp", StringComparison.Ordinal);
        switch (args[0])
        {
            case "read":
                IntPtr ptr;
                if (!CredRead(target, Generic, 0, out ptr))
                    return Marshal.GetLastWin32Error() == NotFound ? "empty" : "error";
                try
                {
                    var item = (Credential)Marshal.PtrToStructure(ptr, typeof(Credential));
                    if (item.BlobSize > 1024 || item.BlobSize % 2 != 0) return "error";
                    string value = Marshal.PtrToStringUni(item.Blob, (int)item.BlobSize / 2);
                    string model = item.Comment ?? "";
                    return Valid(value, model) ? "ok " + value + " " + model : "error";
                }
                finally { CredFree(ptr); }
            case "write":
                string key = Console.ReadLine();
                string id = Console.ReadLine();
                if (!Valid(key, id)) return "error";
                if (gameSession && (!Regex.IsMatch(key, @"\A[0-9a-f]{48}\z")
                    || !Regex.IsMatch(id, @"\A[0-9]{4,5}\z"))) return "error";
                var credential = new Credential {
                    Type = Generic, TargetName = target, UserName = "Rabidora", Comment = id,
                    Persist = gameSession ? Session : LocalMachine, BlobSize = (uint)key.Length * 2,
                    Blob = Marshal.StringToCoTaskMemUni(key)
                };
                try { return CredWrite(ref credential, 0) ? "ok" : "error"; }
                finally { Marshal.ZeroFreeCoTaskMemUnicode(credential.Blob); }
            case "delete":
                return CredDelete(target, Generic, 0) || Marshal.GetLastWin32Error() == NotFound ? "ok" : "error";
            default: return "error";
        }
    }

    static int Main(string[] args)
    {
        if (!Console.IsInputRedirected || !Console.IsOutputRedirected) return 1;
        Console.InputEncoding = Console.OutputEncoding = new UTF8Encoding(false);
        try { Console.WriteLine(Request(args)); }
        catch { Console.WriteLine("error"); }
        return 0;
    }
}
