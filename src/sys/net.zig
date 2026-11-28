// Copyright (C) 2023-2026  Lightpanda (Selecy SAS)
//
// Francis Bouvier <francis@lightpanda.io>
// Pierres Tachoire <pierre@lightpanda.io>
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as
// published by the Free Software Foundation, either version 3 of the
// License, or (at your option) any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License
// along with this program.  If not, see <https://www.gnu.org/licenses/>.

// Errno-checked wrappers over libc/Winsock socket primitives. Zig 0.16 removed these
// from std.posix. This is quicker than moving over to std.Io (especially since
// networking is half-baked).

const std = @import("std");
const builtin = @import("builtin");

const c = std.c;
const posix = std.posix;
const native_os = builtin.target.os.tag;
const is_windows = native_os == .windows;

pub const socket_t = posix.socket_t;
pub const IpAddress = std.Io.net.IpAddress;
pub const INVALID_SOCKET: socket_t = if (is_windows) @ptrFromInt(std.math.maxInt(usize)) else -1;

pub const pollfd = extern struct {
    fd: socket_t,
    events: i16,
    revents: i16,
};

const WinWsaData = extern struct {
    wVersion: u16,
    wHighVersion: u16,
    iMaxSockets: u16,
    iMaxUdpDg: u16,
    lpVendorInfo: ?[*]u8,
    szDescription: [257]u8,
    szSystemStatus: [129]u8,
};

const win_ws2 = struct {
    const FIONBIO: i32 = @bitCast(@as(u32, 0x8004667e));
    const SD_RECEIVE: i32 = 0;
    const SD_SEND: i32 = 1;
    const SD_BOTH: i32 = 2;

    extern "ws2_32" fn WSAStartup(wVersionRequested: u16, lpWSAData: *WinWsaData) callconv(.winapi) i32;
    extern "ws2_32" fn WSAGetLastError() callconv(.winapi) i32;
    extern "ws2_32" fn socket(af: i32, sock_type: i32, protocol: i32) callconv(.winapi) socket_t;
    extern "ws2_32" fn setsockopt(s: socket_t, level: i32, optname: i32, optval: [*]const u8, optlen: i32) callconv(.winapi) i32;
    extern "ws2_32" fn bind(s: socket_t, name: *const anyopaque, namelen: i32) callconv(.winapi) i32;
    extern "ws2_32" fn listen(s: socket_t, backlog: i32) callconv(.winapi) i32;
    extern "ws2_32" fn accept(s: socket_t, addr: ?*anyopaque, addrlen: ?*i32) callconv(.winapi) socket_t;
    extern "ws2_32" fn shutdown(s: socket_t, how: i32) callconv(.winapi) i32;
    extern "ws2_32" fn getsockname(s: socket_t, name: *anyopaque, namelen: *i32) callconv(.winapi) i32;
    extern "ws2_32" fn connect(s: socket_t, name: *const anyopaque, namelen: i32) callconv(.winapi) i32;
    extern "ws2_32" fn recv(s: socket_t, buf: [*]u8, len: i32, flags: i32) callconv(.winapi) i32;
    extern "ws2_32" fn send(s: socket_t, buf: [*]const u8, len: i32, flags: i32) callconv(.winapi) i32;
    extern "ws2_32" fn closesocket(s: socket_t) callconv(.winapi) i32;
    extern "ws2_32" fn ioctlsocket(s: socket_t, cmd: i32, argp: *u32) callconv(.winapi) i32;
    extern "ws2_32" fn WSAPoll(fdArray: [*]pollfd, fds: u32, timeout: i32) callconv(.winapi) i32;
};

pub fn wsaPoll(fds: [*]pollfd, nfds: u32, timeout_ms: i32) i32 {
    return win_ws2.WSAPoll(fds, nfds, timeout_ms);
}

pub const POLL = if (is_windows) struct {
    pub const IN: i16 = 0x0100;
    pub const OUT: i16 = 0x0010;
} else posix.POLL;

pub fn pollSingle(sock: socket_t, events: i16, timeout_ms: i32) !usize {
    if (comptime is_windows) {
        var fds = [_]pollfd{.{ .fd = sock, .events = events, .revents = 0 }};
        const rc = win_ws2.WSAPoll(&fds[0], 1, timeout_ms);
        if (rc < 0) return wsaError(win_ws2.WSAGetLastError());
        return @intCast(rc);
    }
    var fds = [_]posix.pollfd{.{ .fd = sock, .events = events, .revents = 0 }};
    return posix.poll(&fds, timeout_ms);
}

pub const SOCK = if (is_windows) struct {
    pub const STREAM: u32 = 1;
    pub const DGRAM: u32 = 2;
    pub const NONBLOCK: u32 = 0x10000;
    pub const CLOEXEC: u32 = 0x20000;
} else posix.SOCK;

var wsa_initialized = std.atomic.Value(bool).init(false);

pub fn ensureInit() void {
    if (comptime !is_windows) return;
    if (wsa_initialized.load(.acquire)) return;
    var wsa_data: WinWsaData = undefined;
    _ = win_ws2.WSAStartup(0x0202, &wsa_data);
    wsa_initialized.store(true, .release);
}

pub fn family(a: *const IpAddress) u32 {
    return switch (a.*) {
        .ip4 => posix.AF.INET,
        .ip6 => posix.AF.INET6,
    };
}

const Sockaddr = struct {
    storage: posix.sockaddr.storage,
    len: posix.socklen_t,

    pub fn ptr(self: *const Sockaddr) *const posix.sockaddr {
        return @ptrCast(&self.storage);
    }
};

pub fn sockaddrFromAddress(a: *const IpAddress) Sockaddr {
    var out: Sockaddr = .{ .storage = undefined, .len = 0 };
    switch (a.*) {
        .ip4 => |ip4| {
            const sa: *posix.sockaddr.in = @ptrCast(@alignCast(&out.storage));
            sa.* = .{
                .port = std.mem.nativeToBig(u16, ip4.port),
                .addr = @bitCast(ip4.bytes),
            };
            out.len = @sizeOf(posix.sockaddr.in);
        },
        .ip6 => |ip6| {
            const sa: *posix.sockaddr.in6 = @ptrCast(@alignCast(&out.storage));
            sa.* = .{
                .port = std.mem.nativeToBig(u16, ip6.port),
                .addr = ip6.bytes,
                .flowinfo = ip6.flow,
                .scope_id = ip6.interface.index,
            };
            out.len = @sizeOf(posix.sockaddr.in6);
        },
    }
    return out;
}

pub fn addressFromSockaddr(addr: *align(4) const posix.sockaddr) IpAddress {
    switch (addr.family) {
        posix.AF.INET => {
            const sa: *const posix.sockaddr.in = @ptrCast(addr);
            return .{ .ip4 = .{
                .bytes = @bitCast(sa.addr),
                .port = std.mem.bigToNative(u16, sa.port),
            } };
        },
        posix.AF.INET6 => {
            const sa: *const posix.sockaddr.in6 = @ptrCast(addr);
            return .{ .ip6 = .{
                .bytes = sa.addr,
                .port = std.mem.bigToNative(u16, sa.port),
                .flow = sa.flowinfo,
                .interface = .{ .index = sa.scope_id },
            } };
        },
        else => unreachable,
    }
}

pub fn setNonBlocking(sock: socket_t, non_blocking: bool) !void {
    if (comptime is_windows) {
        var mode: u32 = if (non_blocking) 1 else 0;
        if (win_ws2.ioctlsocket(sock, win_ws2.FIONBIO, &mode) != 0) {
            return wsaError(win_ws2.WSAGetLastError());
        }
        return;
    }
    const fl = try fcntl(sock, posix.F.GETFL, 0);
    const nb_bit = @as(u32, @bitCast(posix.O{ .NONBLOCK = true }));
    const new_fl = if (non_blocking) (fl | nb_bit) else (fl & ~nb_bit);
    _ = try fcntl(sock, posix.F.SETFL, new_fl);
}

pub fn socket(domain: u32, socket_type: u32, protocol: u32) !socket_t {
    if (comptime is_windows) {
        ensureInit();
        const nonblock = (socket_type & SOCK.NONBLOCK) != 0;
        const raw_type = socket_type & ~(SOCK.NONBLOCK | SOCK.CLOEXEC);
        const s = win_ws2.socket(@intCast(domain), @intCast(raw_type), @intCast(protocol));
        if (s == INVALID_SOCKET) {
            return wsaError(win_ws2.WSAGetLastError());
        }
        errdefer _ = win_ws2.closesocket(s);
        if (nonblock) {
            try setNonBlocking(s, true);
        }
        return s;
    }

    // Darwin's socket() rejects flag bits in the type argument (its
    // SOCK.NONBLOCK/CLOEXEC are Zig-invented shim values); strip them and
    // apply via fcntl instead. Linux/FreeBSD accept them natively.
    const flag_bits = posix.SOCK.NONBLOCK | posix.SOCK.CLOEXEC;
    const extra: u32 = if (comptime builtin.target.os.tag.isDarwin()) socket_type & flag_bits else 0;
    const rc = c.socket(domain, socket_type & ~extra, protocol);
    if (rc < 0) {
        return errnoError(c.errno(rc));
    }
    errdefer _ = c.close(rc);
    if (extra & posix.SOCK.NONBLOCK != 0) {
        const fl = try fcntl(rc, posix.F.GETFL, 0);
        _ = try fcntl(rc, posix.F.SETFL, fl | @as(u32, @bitCast(posix.O{ .NONBLOCK = true })));
    }
    if (extra & posix.SOCK.CLOEXEC != 0) {
        _ = try fcntl(rc, posix.F.SETFD, posix.FD_CLOEXEC);
    }
    return rc;
}

pub fn setsockopt(sock: socket_t, level: i32, optname: u32, optval: []const u8) !void {
    if (comptime is_windows) {
        if (win_ws2.setsockopt(sock, level, @intCast(optname), optval.ptr, @intCast(optval.len)) != 0) {
            return wsaError(win_ws2.WSAGetLastError());
        }
        return;
    }
    try posix.setsockopt(sock, level, optname, optval);
}

pub fn bind(sock: socket_t, addr: *const posix.sockaddr, len: posix.socklen_t) !void {
    if (comptime is_windows) {
        if (win_ws2.bind(sock, @ptrCast(addr), @intCast(len)) != 0) {
            return wsaError(win_ws2.WSAGetLastError());
        }
        return;
    }
    const rc = c.bind(sock, addr, len);
    if (rc != 0) {
        return errnoError(c.errno(rc));
    }
}

pub fn listen(sock: socket_t, backlog: u31) !void {
    if (comptime is_windows) {
        if (win_ws2.listen(sock, @intCast(backlog)) != 0) {
            return wsaError(win_ws2.WSAGetLastError());
        }
        return;
    }
    const rc = c.listen(sock, backlog);
    if (rc != 0) {
        return errnoError(c.errno(rc));
    }
}

pub fn accept(sock: socket_t, addr: ?*posix.sockaddr, addr_size: ?*posix.socklen_t, flags: u32) !socket_t {
    if (comptime is_windows) {
        const s = win_ws2.accept(sock, @ptrCast(addr), @ptrCast(addr_size));
        if (s == INVALID_SOCKET) {
            return wsaError(win_ws2.WSAGetLastError());
        }
        errdefer _ = win_ws2.closesocket(s);
        if ((flags & SOCK.NONBLOCK) != 0) {
            try setNonBlocking(s, true);
        }
        return s;
    }

    const have_accept4 = !(builtin.target.os.tag.isDarwin() or native_os == .windows or native_os == .haiku);

    const accepted_sock: socket_t = while (true) {
        const rc = if (have_accept4)
            c.accept4(sock, addr, addr_size, flags)
        else
            c.accept(sock, addr, addr_size);

        if (rc < 0) {
            switch (c.errno(rc)) {
                .INTR => continue,
                else => |e| return errnoError(e),
            }
        }
        break rc;
    };

    if (have_accept4 == false) {
        errdefer _ = c.close(accepted_sock);
        if (flags & posix.SOCK.NONBLOCK != 0) {
            const fl = try fcntl(accepted_sock, posix.F.GETFL, 0);
            _ = try fcntl(accepted_sock, posix.F.SETFL, fl | @as(u32, @bitCast(posix.O{ .NONBLOCK = true })));
        }
        if (flags & posix.SOCK.CLOEXEC != 0) {
            _ = try fcntl(accepted_sock, posix.F.SETFD, posix.FD_CLOEXEC);
        }
    }
    return accepted_sock;
}

const ShutdownHow = enum { recv, send, both };

pub fn shutdown(sock: socket_t, how: ShutdownHow) !void {
    if (comptime is_windows) {
        const w_how: i32 = switch (how) {
            .recv => win_ws2.SD_RECEIVE,
            .send => win_ws2.SD_SEND,
            .both => win_ws2.SD_BOTH,
        };
        if (win_ws2.shutdown(sock, w_how) != 0) {
            return wsaError(win_ws2.WSAGetLastError());
        }
        return;
    }
    const c_how: c_int = switch (how) {
        .recv => c.SHUT.RD,
        .send => c.SHUT.WR,
        .both => c.SHUT.RDWR,
    };
    const rc = c.shutdown(sock, c_how);
    if (rc != 0) {
        return errnoError(c.errno(rc));
    }
}

fn getsockname(sock: socket_t, addr: *posix.sockaddr, len: *posix.socklen_t) !void {
    if (comptime is_windows) {
        if (win_ws2.getsockname(sock, @ptrCast(addr), @ptrCast(len)) != 0) {
            return wsaError(win_ws2.WSAGetLastError());
        }
        return;
    }
    const rc = c.getsockname(sock, addr, len);
    if (rc != 0) {
        return errnoError(c.errno(rc));
    }
}

pub fn boundAddress(sock: socket_t) !IpAddress {
    var bound: posix.sockaddr.storage = undefined;
    var bound_len: posix.socklen_t = @sizeOf(posix.sockaddr.storage);
    try getsockname(sock, @ptrCast(&bound), &bound_len);
    return addressFromSockaddr(@ptrCast(&bound));
}

pub fn connect(addr: *const IpAddress) !socket_t {
    const sock = try socket(family(addr), SOCK.STREAM, posix.IPPROTO.TCP);
    errdefer close(sock);
    const sa = sockaddrFromAddress(addr);
    if (comptime is_windows) {
        if (win_ws2.connect(sock, @ptrCast(sa.ptr()), @intCast(sa.len)) != 0) {
            return wsaError(win_ws2.WSAGetLastError());
        }
        return sock;
    }
    const rc = c.connect(sock, sa.ptr(), sa.len);
    if (rc != 0) {
        return errnoError(c.errno(rc));
    }
    return sock;
}

pub fn read(sock: socket_t, buf: []u8) !usize {
    if (comptime is_windows) {
        const max_len: i32 = @intCast(@min(buf.len, std.math.maxInt(i32)));
        const rc = win_ws2.recv(sock, buf.ptr, max_len, 0);
        if (rc < 0) {
            return wsaError(win_ws2.WSAGetLastError());
        }
        return @intCast(rc);
    }
    return posix.read(sock, buf);
}

pub fn writeAll(sock: socket_t, bytes: []const u8) !void {
    var pos: usize = 0;
    while (pos < bytes.len) {
        pos += try write(sock, bytes[pos..]);
    }
}

pub fn write(sock: socket_t, bytes: []const u8) !usize {
    if (comptime is_windows) {
        const max_len: i32 = @intCast(@min(bytes.len, std.math.maxInt(i32)));
        const rc = win_ws2.send(sock, bytes.ptr, max_len, 0);
        if (rc < 0) {
            return wsaError(win_ws2.WSAGetLastError());
        }
        return @intCast(rc);
    }
    const rc = c.write(sock, bytes.ptr, bytes.len);
    if (rc < 0) {
        return switch (c.errno(rc)) {
            .AGAIN => error.WouldBlock,
            .INTR => error.Interrupted,
            .PIPE => error.BrokenPipe,
            .CONNRESET => error.ConnectionResetByPeer,
            else => |e| posix.unexpectedErrno(e),
        };
    }
    return @intCast(rc);
}

pub fn fcntl(fd: posix.fd_t, cmd: i32, arg: usize) !usize {
    if (comptime is_windows) {
        @compileError("fcntl is not supported on Windows");
    }
    const rc = c.fcntl(fd, @as(c_int, cmd), arg);
    if (rc < 0) {
        return errnoError(c.errno(rc));
    }
    return @intCast(rc);
}

pub fn close(sock: socket_t) void {
    if (comptime is_windows) {
        _ = win_ws2.closesocket(sock);
        return;
    }
    switch (c.errno(c.close(sock))) {
        .BADF => unreachable, // Always a race condition.
        .INTR => {}, // This is still a success. See https://github.com/ziglang/zig/issues/2425
        else => {},
    }
}

/// Creates a connected non-blocking loopback TCP socket pair `[read_end, write_end]`.
/// Used on Windows where `socketpair(AF.LOCAL, ...)` and `eventfd` do not exist.
pub fn socketpairLoopback() ![2]socket_t {
    const addr: IpAddress = .{ .ip4 = .loopback(0) };
    const listener = try socket(posix.AF.INET, SOCK.STREAM, posix.IPPROTO.TCP);
    defer close(listener);

    const sa = sockaddrFromAddress(&addr);
    try bind(listener, sa.ptr(), sa.len);
    try listen(listener, 1);

    const bound = try boundAddress(listener);
    const writer = try connect(&bound);
    errdefer close(writer);

    const reader = try accept(listener, null, null, SOCK.NONBLOCK);
    errdefer close(reader);
    try setNonBlocking(writer, true);

    return .{ reader, writer };
}

pub fn epoll_create1(flags: u32) !i32 {
    const rc = c.epoll_create1(flags);
    return switch (c.errno(rc)) {
        .SUCCESS => return @intCast(rc),
        .INVAL => unreachable,
        .MFILE => error.ProcessFdQuotaExceeded,
        .NFILE => error.SystemFdQuotaExceeded,
        .NOMEM => error.SystemResources,
        else => error.Unexpected,
    };
}

pub fn eventfd(initval: u32, flags: u32) !i32 {
    const rc = c.eventfd(initval, flags);
    return switch (c.errno(rc)) {
        .SUCCESS => @intCast(rc),
        .INVAL => unreachable, // invalid parameters
        .MFILE => error.ProcessFdQuotaExceeded,
        .NFILE => error.SystemFdQuotaExceeded,
        .NODEV => error.SystemResources,
        .NOMEM => error.SystemResources,
        else => error.Unexpected,
    };
}

pub fn epoll_ctl(epfd: i32, op: u32, fd: i32, event: ?*c.epoll_event) !void {
    const rc = c.epoll_ctl(epfd, op, fd, event);
    return switch (c.errno(rc)) {
        .SUCCESS => {},
        .BADF => unreachable, // always a race condition if this happens
        .EXIST => error.FileDescriptorAlreadyPresentInSet,
        .INVAL => unreachable,
        .LOOP => error.OperationCausesCircularLoop,
        .NOENT => error.FileDescriptorNotRegistered,
        .NOMEM => error.SystemResources,
        .NOSPC => error.UserResourceLimitReached,
        .PERM => error.FileDescriptorIncompatibleWithEpoll,
        else => error.Unexpected,
    };
}

pub fn epoll_wait(epfd: i32, events: []c.epoll_event, timeout: i32) usize {
    while (true) {
        // TODO get rid of the @intCast
        const rc = c.epoll_wait(epfd, events.ptr, @intCast(events.len), timeout);
        switch (posix.errno(rc)) {
            .SUCCESS => return @intCast(rc),
            .INTR => continue,
            .BADF => unreachable,
            .FAULT => unreachable,
            .INVAL => unreachable,
            else => unreachable,
        }
    }
}

pub fn kqueue() !i32 {
    const rc = c.kqueue();
    return switch (c.errno(rc)) {
        .SUCCESS => @intCast(rc),
        .MFILE => error.ProcessFdQuotaExceeded,
        .NFILE => error.SystemFdQuotaExceeded,
        else => error.Unexpected,
    };
}

pub fn kevent(kq: i32, changes: []const c.Kevent, events: []c.Kevent, timeout: ?*const c.timespec) !usize {
    while (true) {
        const rc = c.kevent(kq, changes.ptr, @intCast(changes.len), events.ptr, @intCast(events.len), timeout);
        switch (c.errno(rc)) {
            .SUCCESS => return @intCast(rc),
            .INTR => continue,
            .BADF => unreachable, // always a race condition if this happens
            .FAULT => unreachable,
            .INVAL => unreachable,
            .ACCES => return error.AccessDenied,
            .NOENT => return error.EventNotFound,
            .NOMEM => return error.SystemResources,
            .SRCH => return error.ProcessNotFound,
            else => return error.Unexpected,
        }
    }
}

fn wsaError(e: i32) anyerror {
    return switch (e) {
        10035 => error.WouldBlock, // WSAEWOULDBLOCK
        10013 => error.AccessDenied, // WSAEACCES
        10048 => error.AddressInUse, // WSAEADDRINUSE
        10049 => error.AddressNotAvailable, // WSAEADDRNOTAVAIL
        10022 => error.InvalidArgument, // WSAEINVAL
        10024 => error.ProcessFdQuotaExceeded, // WSAEMFILE
        10055 => error.SystemResources, // WSAENOBUFS
        10038 => error.NotASocket, // WSAENOTSOCK
        10057 => error.SocketNotConnected, // WSAENOTCONN
        10053 => error.ConnectionAborted, // WSAECONNABORTED
        10054 => error.ConnectionResetByPeer, // WSAECONNRESET
        10004 => error.Interrupted, // WSAEINTR
        else => error.Unexpected,
    };
}

fn errnoError(e: posix.E) anyerror {
    return switch (e) {
        .AGAIN => error.WouldBlock,
        .ACCES => error.AccessDenied,
        .ADDRINUSE => error.AddressInUse,
        .ADDRNOTAVAIL => error.AddressNotAvailable,
        .INVAL => error.InvalidArgument,
        .MFILE => error.ProcessFdQuotaExceeded,
        .NFILE => error.SystemFdQuotaExceeded,
        .NOBUFS, .NOMEM => error.SystemResources,
        .NOTSOCK => error.NotASocket,
        .NOTCONN => error.SocketNotConnected,
        .CONNABORTED => error.ConnectionAborted,
        .INTR => error.Interrupted,
        else => posix.unexpectedErrno(e),
    };
}
