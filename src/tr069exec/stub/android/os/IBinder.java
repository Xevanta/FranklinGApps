package android.os;

// Compile-time stub only — at runtime ART links the real android.os.IBinder
public interface IBinder {
    boolean transact(int code, Parcel data, Parcel reply, int flags);
}
