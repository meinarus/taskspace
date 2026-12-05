import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

abstract class TaskspaceMutex {
  Future<T> synchronized<T>(Future<T> Function() action);
}

class InMemoryTaskspaceMutex implements TaskspaceMutex {
  Future<void>? _tail;
  final Object _zoneKey = Object();

  @override
  Future<T> synchronized<T>(Future<T> Function() action) {
    if (Zone.current[_zoneKey] == true) {
      return action();
    }
    final previous = _tail;
    final completer = Completer<void>();
    _tail = completer.future;

    Future<T> run() async {
      if (previous != null) {
        await previous;
      }
      try {
        return await runZoned(action, zoneValues: {_zoneKey: true});
      } finally {
        if (identical(_tail, completer.future)) {
          _tail = null;
        }
        completer.complete();
      }
    }

    return run();
  }
}

/// OS lifetime-bound mutex shared across isolates/engines in the same process
/// and across processes, with zero timeout-based lock stealing.
///
/// - On Android / Linux / macOS / iOS: opens a fresh file descriptor per
///   acquisition and acquires a kernel `flock(fd, LOCK_EX | LOCK_NB)`.
///   Because `flock(2)` locks are bound to the open file description (unlike
///   POSIX `fcntl` byte-range locks), two Flutter engines in the same process
///   strictly exclude each other and the kernel releases the lock immediately
///   if the holding process dies.
/// - On Windows: opens the lock file via `CreateFileW` with `dwShareMode = 0`
///   so the OS kernel enforces exclusive handle-lifetime exclusion.
class OsFileTaskspaceMutex implements TaskspaceMutex {
  OsFileTaskspaceMutex({
    Future<File> Function()? lockFileProvider,
    this.lockFileName = 'brightspace_sync.lock',
    this.pollInterval = const Duration(milliseconds: 15),
  }) : _explicitLockFileProvider = lockFileProvider;

  final Future<File> Function()? _explicitLockFileProvider;
  final String lockFileName;
  final Duration pollInterval;
  final Object _zoneKey = Object();
  final InMemoryTaskspaceMutex _fallback = InMemoryTaskspaceMutex();

  static Future<File> defaultLockFile(String fileName) async {
    final directory = await getApplicationSupportDirectory();
    return File(p.join(directory.path, fileName));
  }

  static Future<File> defaultBrightspaceLockFile() =>
      defaultLockFile('brightspace_sync.lock');

  static Future<File> defaultRemindersLockFile() =>
      defaultLockFile('reminders.lock');

  @override
  Future<T> synchronized<T>(Future<T> Function() action) async {
    if (Zone.current[_zoneKey] == true) {
      return action();
    }
    if (kIsWeb) {
      return _fallback.synchronized(action);
    }

    File lockFile;
    final explicitProvider = _explicitLockFileProvider;
    if (explicitProvider != null) {
      lockFile = await explicitProvider();
    } else if (Platform.environment.containsKey('FLUTTER_TEST')) {
      return _fallback.synchronized(action);
    } else {
      try {
        lockFile = await defaultLockFile(lockFileName);
      } on MissingPluginException {
        return _fallback.synchronized(action);
      } on PlatformException {
        return _fallback.synchronized(action);
      } on Error {
        // Pure Dart unit tests without WidgetsFlutterBinding initialized.
        return _fallback.synchronized(action);
      }
    }

    if (Platform.isWindows) {
      return _synchronizedWindows(lockFile, action);
    }
    if (Platform.isAndroid ||
        Platform.isLinux ||
        Platform.isMacOS ||
        Platform.isIOS) {
      return _synchronizedPosix(lockFile, action);
    }
    return _fallback.synchronized(action);
  }

  Future<T> _synchronizedWindows<T>(
    File lockFile,
    Future<T> Function() action,
  ) async {
    lockFile.parent.createSync(recursive: true);
    final bindings = _WindowsLockBindings.instance;
    final handle = await _acquireWindowsHandle(bindings, lockFile.path);
    try {
      return await runZoned(action, zoneValues: {_zoneKey: true});
    } finally {
      bindings.closeHandle(handle);
    }
  }

  Future<int> _acquireWindowsHandle(
    _WindowsLockBindings bindings,
    String path,
  ) async {
    while (true) {
      final result = bindings.tryOpenExclusive(path);
      if (result.handle != _WindowsLockBindings.invalidHandleValue) {
        return result.handle;
      }
      if (result.error == _WindowsLockBindings.errorSharingViolation ||
          result.error == _WindowsLockBindings.errorLockViolation) {
        await Future<void>.delayed(pollInterval);
        continue;
      }
      throw FileSystemException(
        'Could not acquire OS file lock (Win32 error ${result.error}).',
        path,
      );
    }
  }

  Future<T> _synchronizedPosix<T>(
    File lockFile,
    Future<T> Function() action,
  ) async {
    lockFile.createSync(recursive: true);
    final bindings = _PosixLockBindings.instance;
    final fd = await _acquirePosixFd(bindings, lockFile.path);
    try {
      return await runZoned(action, zoneValues: {_zoneKey: true});
    } finally {
      bindings.closeFd(fd);
    }
  }

  Future<int> _acquirePosixFd(_PosixLockBindings bindings, String path) async {
    while (true) {
      final fd = bindings.openReadWrite(path);
      if (fd < 0) {
        throw FileSystemException('Could not open OS lock file.', path);
      }
      if (bindings.tryFlockExclusive(fd)) {
        return fd;
      }
      bindings.closeFd(fd);
      await Future<void>.delayed(pollInterval);
    }
  }
}

final TaskspaceMutex sharedBrightspaceMutex = OsFileTaskspaceMutex(
  lockFileName: 'brightspace_sync.lock',
);

final TaskspaceMutex sharedRemindersMutex = OsFileTaskspaceMutex(
  lockFileName: 'reminders.lock',
);

typedef _CreateFileWNative = IntPtr Function(
  Pointer<Uint16> lpFileName,
  Uint32 dwDesiredAccess,
  Uint32 dwShareMode,
  Pointer<Void> lpSecurityAttributes,
  Uint32 dwCreationDisposition,
  Uint32 dwFlagsAndAttributes,
  IntPtr hTemplateFile,
);
typedef _CreateFileWDart = int Function(
  Pointer<Uint16> lpFileName,
  int dwDesiredAccess,
  int dwShareMode,
  Pointer<Void> lpSecurityAttributes,
  int dwCreationDisposition,
  int dwFlagsAndAttributes,
  int hTemplateFile,
);

typedef _CloseHandleNative = Int32 Function(IntPtr hObject);
typedef _CloseHandleDart = int Function(int hObject);

typedef _GetLastErrorNative = Uint32 Function();
typedef _GetLastErrorDart = int Function();

typedef _LocalAllocNative = Pointer<Void> Function(
  Uint32 uFlags,
  IntPtr uBytes,
);
typedef _LocalAllocDart = Pointer<Void> Function(int uFlags, int uBytes);

typedef _LocalFreeNative = Pointer<Void> Function(Pointer<Void> hMem);
typedef _LocalFreeDart = Pointer<Void> Function(Pointer<Void> hMem);

class _WindowsLockBindings {
  _WindowsLockBindings._() {
    final kernel32 = DynamicLibrary.open('kernel32.dll');
    _createFileW = kernel32
        .lookupFunction<_CreateFileWNative, _CreateFileWDart>('CreateFileW');
    _closeHandle = kernel32
        .lookupFunction<_CloseHandleNative, _CloseHandleDart>('CloseHandle');
    _getLastError = kernel32
        .lookupFunction<_GetLastErrorNative, _GetLastErrorDart>('GetLastError');
    _localAlloc = kernel32.lookupFunction<_LocalAllocNative, _LocalAllocDart>(
      'LocalAlloc',
    );
    _localFree = kernel32.lookupFunction<_LocalFreeNative, _LocalFreeDart>(
      'LocalFree',
    );
  }

  static final _WindowsLockBindings instance = _WindowsLockBindings._();

  static const int genericRead = 0x80000000;
  static const int genericWrite = 0x40000000;
  static const int openAlways = 4;
  static const int fileAttributeNormal = 0x80;
  static const int invalidHandleValue = -1;
  static const int errorSharingViolation = 32;
  static const int errorLockViolation = 33;

  late final _CreateFileWDart _createFileW;
  late final _CloseHandleDart _closeHandle;
  late final _GetLastErrorDart _getLastError;
  late final _LocalAllocDart _localAlloc;
  late final _LocalFreeDart _localFree;

  ({int handle, int error}) tryOpenExclusive(String path) {
    final units = path.codeUnits;
    final byteCount = (units.length + 1) * 2;
    final raw = _localAlloc(0, byteCount);
    if (raw == nullptr) {
      throw const OSError('LocalAlloc failed');
    }
    try {
      final buffer = raw.cast<Uint16>().asTypedList(units.length + 1);
      buffer.setRange(0, units.length, units);
      buffer[units.length] = 0;
      final handle = _createFileW(
        raw.cast<Uint16>(),
        genericRead | genericWrite,
        0,
        nullptr,
        openAlways,
        fileAttributeNormal,
        0,
      );
      if (handle == invalidHandleValue) {
        return (handle: handle, error: _getLastError());
      }
      return (handle: handle, error: 0);
    } finally {
      _localFree(raw);
    }
  }

  void closeHandle(int handle) {
    if (handle != invalidHandleValue) {
      _closeHandle(handle);
    }
  }
}

typedef _OpenPosixNative = Int32 Function(
  Pointer<Uint8> path,
  Int32 flags,
  VarArgs<(Int32,)>,
);
typedef _OpenPosixDart = int Function(Pointer<Uint8> path, int flags, int mode);

typedef _FlockNative = Int32 Function(Int32 fd, Int32 operation);
typedef _FlockDart = int Function(int fd, int operation);

typedef _ClosePosixNative = Int32 Function(Int32 fd);
typedef _ClosePosixDart = int Function(int fd);

typedef _MallocNative = Pointer<Void> Function(IntPtr size);
typedef _MallocDart = Pointer<Void> Function(int size);

typedef _FreeNative = Void Function(Pointer<Void> ptr);
typedef _FreeDart = void Function(Pointer<Void> ptr);

class _PosixLockBindings {
  _PosixLockBindings._() {
    final libc = DynamicLibrary.process();
    _open = libc.lookupFunction<_OpenPosixNative, _OpenPosixDart>('open');
    _flock = libc.lookupFunction<_FlockNative, _FlockDart>('flock');
    _close = libc.lookupFunction<_ClosePosixNative, _ClosePosixDart>('close');
    _malloc = libc.lookupFunction<_MallocNative, _MallocDart>('malloc');
    _free = libc.lookupFunction<_FreeNative, _FreeDart>('free');
  }

  static final _PosixLockBindings instance = _PosixLockBindings._();

  static const int _oRdWr = 2;
  static const int _lockEx = 2;
  static const int _lockNb = 4;
  static const int _mode0600 = 0x180;

  static int get _oCreat =>
      (Platform.isMacOS || Platform.isIOS) ? 0x0200 : 0x40;

  late final _OpenPosixDart _open;
  late final _FlockDart _flock;
  late final _ClosePosixDart _close;
  late final _MallocDart _malloc;
  late final _FreeDart _free;

  int openReadWrite(String path) {
    final bytes = utf8.encode(path);
    final raw = _malloc(bytes.length + 1);
    if (raw == nullptr) {
      throw const OSError('malloc failed');
    }
    try {
      final buffer = raw.cast<Uint8>().asTypedList(bytes.length + 1);
      buffer.setRange(0, bytes.length, bytes);
      buffer[bytes.length] = 0;
      return _open(raw.cast<Uint8>(), _oRdWr | _oCreat, _mode0600);
    } finally {
      _free(raw);
    }
  }

  bool tryFlockExclusive(int fd) => _flock(fd, _lockEx | _lockNb) == 0;

  void closeFd(int fd) {
    if (fd >= 0) {
      _close(fd);
    }
  }
}
