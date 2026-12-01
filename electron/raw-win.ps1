param([string]$Printer,[string]$File)
$ErrorActionPreference='Stop'
Add-Type @'
using System; using System.Runtime.InteropServices;
public static class RawPrinter {
 [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)] public class DOC {public string name="Royal POS"; public string output=null; public string type="RAW";}
 [DllImport("winspool.drv",CharSet=CharSet.Unicode,SetLastError=true)] static extern bool OpenPrinter(string name,out IntPtr h,IntPtr p);
 [DllImport("winspool.drv",CharSet=CharSet.Unicode,SetLastError=true)] static extern int StartDocPrinter(IntPtr h,int level,DOC doc);
 [DllImport("winspool.drv",SetLastError=true)] static extern bool StartPagePrinter(IntPtr h);
 [DllImport("winspool.drv",SetLastError=true)] static extern bool WritePrinter(IntPtr h,byte[] b,int count,out int written);
 [DllImport("winspool.drv")] static extern bool EndPagePrinter(IntPtr h);
 [DllImport("winspool.drv")] static extern bool EndDocPrinter(IntPtr h);
 [DllImport("winspool.drv")] static extern bool ClosePrinter(IntPtr h);
 public static void Send(string name,byte[] b){IntPtr h; if(!OpenPrinter(name,out h,IntPtr.Zero))throw new Exception("OpenPrinter failed");try{if(StartDocPrinter(h,1,new DOC())==0)throw new Exception("StartDoc failed");try{if(!StartPagePrinter(h))throw new Exception("StartPage failed");try{int n;if(!WritePrinter(h,b,b.Length,out n)||n!=b.Length)throw new Exception("WritePrinter incomplete");}finally{EndPagePrinter(h);}}finally{EndDocPrinter(h);}}finally{ClosePrinter(h);}}
}
'@
[RawPrinter]::Send($Printer,[IO.File]::ReadAllBytes($File))
