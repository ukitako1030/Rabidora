using System;
using System.Globalization;
using System.Linq;
using System.Speech.Recognition;
using System.Text;
using System.Threading;

internal static class RabidoraVoice
{
    static int replyPort;
    static string challenge;
    static int Main(string[] args)
    {
        if (args.Length == 3 && args[0].StartsWith("--") && int.TryParse(args[1], out replyPort))
        {
            if (replyPort < 1024 || replyPort > 65535 || args[2].Length != 32) return 2;
            challenge = args[2];
            args = new[] { args[0] };
        }
        else Console.OutputEncoding = new UTF8Encoding(false);
        try
        {
            if (args.Length == 1 && args[0] == "--slow-probe") {
                Thread.Sleep(1200);
                return Output("OK|ja-JP", 0);
            }
            RecognizerInfo info = SpeechRecognitionEngine.InstalledRecognizers()
                .FirstOrDefault(r => r.Culture.Name.Equals("ja-JP", StringComparison.OrdinalIgnoreCase));
            if (info == null) return Output("ERR|no_recognizer", 1);
            if (args.Length == 0 || (args.Length == 1 && args[0] == "--probe"))
                return Output("OK|ja-JP", 0);
            bool listen = args.Length == 1 && args[0] == "--listen";
            bool microphone = listen || (args.Length == 1 && args[0] == "--once");
            bool wav = args.Length == 2 && args[0] == "--wav";
            if (!microphone && !wav) return Output("ERR|failed", 1);
            using (var engine = new SpeechRecognitionEngine(info))
            using (var done = new ManualResetEvent(false))
            {
                var commands = new Choices(new string[] {
                    "待って", "こっちに来て", "右のスイッチに乗って", "そこの端末をハッキングして", "私が渡ったら切り替えて", "進んで", "ヒント",
                    "記憶のかけら取って", "記憶のかけらを取って", "記憶のかけらを取ってきて", "記憶のかけらを拾って",
                    "かけら取って", "かけらを回収して", "かけらはどこ", "記憶のかけらはどこ", "かけらの場所を教えて",
                    "記憶のかけらの場所を教えて", "かけらを取らないで", "それお願い", "それでお願い"
                });
                var commandGrammar = new Grammar(new GrammarBuilder(commands) { Culture = info.Culture });
                commandGrammar.Priority = 10;
                engine.LoadGrammar(commandGrammar);
                engine.LoadGrammar(new DictationGrammar());
                engine.InitialSilenceTimeout = TimeSpan.FromSeconds(6);
                engine.BabbleTimeout = TimeSpan.FromSeconds(6);
                engine.EndSilenceTimeout = TimeSpan.FromMilliseconds(500);
                string result = null;
                float confidence = 0.0f;
                bool timedOut = false;
                engine.SpeechRecognized += (s, e) =>
                {
                    if (e.Result == null) return;
                    result = e.Result.Text;
                    confidence = e.Result.Confidence;
                };
                engine.RecognizeCompleted += (s, e) => { timedOut = e.InitialSilenceTimeout || e.BabbleTimeout; done.Set(); };
                try
                {
                    if (microphone) engine.SetInputToDefaultAudioDevice();
                    else engine.SetInputToWaveFile(args[1]);
                }
                catch { return Output(microphone ? "ERR|no_microphone" : "ERR|failed", 1); }
                engine.RecognizeAsync(RecognizeMode.Single);
                bool completed = done.WaitOne(TimeSpan.FromSeconds(6));
                if (!completed) { engine.RecognizeAsyncCancel(); done.WaitOne(1000); }
                if (!String.IsNullOrWhiteSpace(result))
                {
                    string text = result.Replace('\r', ' ').Replace('\n', ' ').Replace('|', ' ');
                    string prefix = listen ? "HEARD|" + confidence.ToString("R", CultureInfo.InvariantCulture) + "|" : "OK|";
                    return Output(prefix + text, 0);
                }
                return Output(!completed || timedOut ? "ERR|timeout" : "ERR|no_match", 1);
            }
        }
        catch { return Output("ERR|failed", 1); }
    }
    static int Output(string text, int exitCode) {
        if (challenge == null) Console.WriteLine(text);
        else
        {
            try {
                using (var client = new System.Net.Sockets.UdpClient())
                {
                    var data = Encoding.UTF8.GetBytes(challenge + "|" + text);
                    client.Send(data, data.Length, new System.Net.IPEndPoint(System.Net.IPAddress.Loopback, replyPort));
                }
            } catch { return 1; }
        }
        return exitCode;
    }
}

