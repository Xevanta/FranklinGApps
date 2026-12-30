package android.os;

// Compile-time stub only — at runtime ART links the real android.os.Parcel
public class Parcel {
    public static Parcel obtain() { throw new RuntimeException("stub"); }
    public void recycle() {}
    public void writeInterfaceToken(String name) {}
    public void writeInt(int v) {}
    public void writeStringArray(String[] v) {}
    public void writeString(String v) {}
    public void readException() {}
    public IBinder readStrongBinder() { return null; }
    public String readString() { return null; }
    public int[] createIntArray() { return null; }
    public String[] createStringArray() { return null; }
    public int dataSize() { return 0; }
}
