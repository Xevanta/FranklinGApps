import android.os.IBinder;
import android.os.Parcel;

public class Tr069Exec {
    static final String SVC = "tr069native";
    static final String SVC_IFACE = "com.iwedia.tr069native.ITR069NativeService";
    static final String PROC_IFACE = "com.iwedia.tr069native.IProcessHelper";
    static final String CMD_IFACE = "com.iwedia.tr069native.ICommandHelper";
    static final String TEMP_IFACE = "com.iwedia.tr069native.ITemperatureHelper";

    static IBinder svc;
    static IBinder proc;
    static IBinder cmd;
    static IBinder temp;

    public static void main(String[] args) {
        try {
            Class<?> smClass = Class.forName("android.os.ServiceManager");
            svc = (IBinder) smClass.getMethod("getService", String.class).invoke(null, SVC);
            if (svc == null) { System.err.println("ERR: tr069native service not found"); return; }

            String mode = args.length > 0 ? args[0] : "-";

            if (mode.equals("exec")) {
                // args: exec <type> <cmd0> [cmd1 ...]
                if (args.length < 3) { System.err.println("usage: exec <type:int> <cmd...>"); return; }
                int type = Integer.parseInt(args[1]);
                String[] cmds = new String[args.length - 2];
                System.arraycopy(args, 2, cmds, 0, cmds.length);
                String out = execCommand(type, cmds);
                System.out.println(out == null ? "" : out);
            } else if (mode.equals("pids")) {
                int[] r = procCall1();
                if (r == null) { System.out.println("null"); return; }
                StringBuilder sb = new StringBuilder();
                for (int i = 0; i < r.length; i++) { if (i>0) sb.append(' '); sb.append(r[i]); }
                System.out.println(sb);
            } else if (mode.equals("cpu")) {
                int[] r = procCall1();
                System.out.println(r == null ? "null" : ("fallback pids=" + r.length));
            } else if (mode.equals("pidcmd")) {
                int pid = Integer.parseInt(args[1]);
                String out = procCall3(pid);
                System.out.println(out == null ? "" : out);
            } else if (mode.equals("pidstat")) {
                int pid = Integer.parseInt(args[1]);
                String[] r = procCall2(pid);
                if (r == null) { System.out.println("null"); return; }
                StringBuilder sb = new StringBuilder();
                for (int i = 0; i < r.length; i++) { if (i>0) sb.append('|'); sb.append(r[i]); }
                System.out.println(sb);
            } else if (mode.equals("temp")) {
                ensureHelper(3);
                Parcel d2 = Parcel.obtain(), r2 = Parcel.obtain();
                try {
                    d2.writeInterfaceToken(TEMP_IFACE);
                    boolean ok = temp.transact(1, d2, r2, 0);
                    if (!ok) { System.err.println("ERR: temp transact failed"); return; }
                    r2.readException();
                    int[] vals = r2.createIntArray();
                    StringBuilder sb = new StringBuilder();
                    if (vals != null) for (int i = 0; i < vals.length; i++) { if (i>0) sb.append(' '); sb.append(vals[i]); }
                    System.out.println("temps: " + sb);
                } finally { d2.recycle(); r2.recycle(); }
            } else if (mode.equals("probe")) {
                // args: probe <ifaceCode> <transactCode>
                int hc = Integer.parseInt(args[1]);
                int tc = Integer.parseInt(args[2]);
                ensureHelper(hc);
                Parcel d2 = Parcel.obtain(), r2 = Parcel.obtain();
                try {
                    d2.writeInterfaceToken(ifaceName(hc));
                    boolean ok = helperFor(hc).transact(tc, d2, r2, 0);
                    System.out.println("probe ok=" + ok + " replyLen=" + (r2 == null ? -1 : r2.dataSize()));
                } finally { d2.recycle(); r2.recycle(); }
            } else {
                System.err.println("modes: exec pidcmd pidstat temp (see source)");
            }
        } catch (Throwable t) {
            StackTraceElement[] st = t.getStackTrace();
            String tail = (st != null && st.length > 0) ? (" @" + st[0]) : "";
            System.err.println("EXC: " + t.getClass().getSimpleName() + ": " + t.getMessage() + tail);
        }
    }

    static String ifaceName(int hc) {
        return hc == 1 ? PROC_IFACE : hc == 2 ? CMD_IFACE : hc == 3 ? TEMP_IFACE : "com.iwedia.tr069native.IEmmcDumpHelper";
    }

    static IBinder helperFor(int hc) { return hc == 1 ? proc : hc == 2 ? cmd : hc == 3 ? temp : null; }

    static void ensureHelper(int hc) throws Exception {
        if (helperFor(hc) != null) return;
        Parcel d = Parcel.obtain(), r = Parcel.obtain();
        try {
            d.writeInterfaceToken(SVC_IFACE);
            boolean ok = svc.transact(hc, d, r, 0);
            if (!ok) throw new RuntimeException("svc transact " + hc + " failed");
            r.readException();
            IBinder b = r.readStrongBinder();
            if (b == null) throw new RuntimeException("helper null for " + hc);
            switch (hc) {
                case 1: proc = b; break;
                case 2: cmd = b; break;
                case 3: temp = b; break;
                default: break;
            }
        } finally { d.recycle(); r.recycle(); }
    }

    static String execCommand(int type, String[] cmds) throws Exception {
        ensureHelper(2);
        Parcel d2 = Parcel.obtain(), r2 = Parcel.obtain();
        try {
            d2.writeInterfaceToken(CMD_IFACE);
            d2.writeInt(type);
            d2.writeStringArray(cmds);
            boolean ok = cmd.transact(1, d2, r2, 0);
            if (!ok) throw new RuntimeException("cmd transact failed");
            r2.readException();
            return r2.readString();
        } finally { d2.recycle(); r2.recycle(); }
    }

    static int[] procCall1() throws Exception {
        ensureHelper(1);
        Parcel d2 = Parcel.obtain(), r2 = Parcel.obtain();
        try {
            d2.writeInterfaceToken(PROC_IFACE);
            boolean ok = proc.transact(1, d2, r2, 0);
            if (!ok) throw new RuntimeException("proc getPids failed");
            r2.readException();
            return r2.createIntArray();
        } finally { d2.recycle(); r2.recycle(); }
    }

    static String[] procCall2(int pid) throws Exception {
        ensureHelper(1);
        Parcel d2 = Parcel.obtain(), r2 = Parcel.obtain();
        try {
            d2.writeInterfaceToken(PROC_IFACE);
            d2.writeInt(pid);
            boolean ok = proc.transact(2, d2, r2, 0);
            if (!ok) throw new RuntimeException("proc getPidStats failed");
            r2.readException();
            return r2.createStringArray();
        } finally { d2.recycle(); r2.recycle(); }
    }

    static String procCall3(int pid) throws Exception {
        ensureHelper(1);
        Parcel d2 = Parcel.obtain(), r2 = Parcel.obtain();
        try {
            d2.writeInterfaceToken(PROC_IFACE);
            d2.writeInt(pid);
            boolean ok = proc.transact(3, d2, r2, 0);
            if (!ok) throw new RuntimeException("proc getPidExecCMD failed");
            r2.readException();
            return r2.readString();
        } finally { d2.recycle(); r2.recycle(); }
    }
}
