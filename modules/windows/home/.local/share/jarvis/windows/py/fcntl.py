"""fcntl for the kit's Python scripts on Windows, which has none (jrun-py puts this folder first on PYTHONPATH).

Only flock, the one call the scripts make: flock(file or descriptor, LOCK_EX or LOCK_SH, plus LOCK_NB) and
flock(f, LOCK_UN). It locks one byte far past the end of the file with LockFileEx, so like flock it holds off other
flock callers on that file and leaves reading and writing the file itself alone (a Windows lock on the data would block
those). Closing the file lets go, as with flock. LOCK_NB on a held lock raises BlockingIOError, as on Linux."""
import ctypes
import msvcrt
from ctypes import wintypes

LOCK_SH, LOCK_EX, LOCK_NB, LOCK_UN = 1, 2, 4, 8

_k32 = ctypes.WinDLL("kernel32", use_last_error=True)


class _Overlapped(ctypes.Structure):
    _fields_ = [("Internal", ctypes.c_size_t), ("InternalHigh", ctypes.c_size_t),
                ("Offset", wintypes.DWORD), ("OffsetHigh", wintypes.DWORD), ("hEvent", wintypes.HANDLE)]


_k32.LockFileEx.argtypes = [wintypes.HANDLE, wintypes.DWORD, wintypes.DWORD, wintypes.DWORD, wintypes.DWORD,
                            ctypes.POINTER(_Overlapped)]
_k32.LockFileEx.restype = wintypes.BOOL
_k32.UnlockFileEx.argtypes = [wintypes.HANDLE, wintypes.DWORD, wintypes.DWORD, wintypes.DWORD,
                              ctypes.POINTER(_Overlapped)]
_k32.UnlockFileEx.restype = wintypes.BOOL

_EXCLUSIVE, _FAIL_IMMEDIATELY = 0x2, 0x1
_ERROR_LOCK_VIOLATION, _ERROR_IO_PENDING, _ERROR_NOT_LOCKED = 33, 997, 158


def _where():
    return _Overlapped(Offset=0xFFFFFFFE, OffsetHigh=0x7FFFFFFF)   # one byte near 2**63: past any real file's data


def flock(f, operation):
    fd = f if isinstance(f, int) else f.fileno()
    handle = msvcrt.get_osfhandle(fd)
    if operation & LOCK_UN:
        if not _k32.UnlockFileEx(handle, 0, 1, 0, ctypes.byref(_where())):
            err = ctypes.get_last_error()
            if err != _ERROR_NOT_LOCKED:   # flock: unlocking what isn't locked is fine
                raise ctypes.WinError(err)
        return None
    if not operation & (LOCK_EX | LOCK_SH):
        raise ValueError("flock: LOCK_EX, LOCK_SH or LOCK_UN")
    flags = (_EXCLUSIVE if operation & LOCK_EX else 0) | (_FAIL_IMMEDIATELY if operation & LOCK_NB else 0)
    if not _k32.LockFileEx(handle, flags, 0, 1, 0, ctypes.byref(_where())):
        err = ctypes.get_last_error()
        if err in (_ERROR_LOCK_VIOLATION, _ERROR_IO_PENDING) and operation & LOCK_NB:
            raise BlockingIOError(11, "Resource temporarily unavailable")
        raise ctypes.WinError(err)
    return None
