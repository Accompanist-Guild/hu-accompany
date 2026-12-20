"""Advertises this Django server on the LAN via mDNS/Bonjour.

The Flutter app has no fixed IP to call — dev machines hop between
networks/DHCP leases — so instead of hardcoding an address, the app
discovers this service by name (see Frontend/app/lib/ServerDiscovery.dart).
"""

import atexit
import logging
import socket
import threading

from zeroconf import ServiceInfo, Zeroconf

SERVICE_TYPE = "_huaccompany._tcp.local."
SERVICE_NAME = f"hu-accompany-backend.{SERVICE_TYPE}"

# How often to check whether the Mac's address has changed (new Wi-Fi, a
# new DHCP lease, waking from sleep). The announcement is tied to one
# address, so a stale one leaves the app unable to find the server.
WATCH_SECONDS = 10

log = logging.getLogger(__name__)

_zeroconf: Zeroconf | None = None
_ip: str | None = None
_port = 8000
_lock = threading.Lock()
_stop = threading.Event()


def _local_ip() -> str:
    # Doesn't actually send anything (UDP), just asks the OS which local
    # interface it would use to reach an external address, which is a
    # reliable way to find the LAN-facing IP even with no default route.
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        s.connect(("8.8.8.8", 80))
        return s.getsockname()[0]
    except OSError:
        return "127.0.0.1"
    finally:
        s.close()


def server_name(hostname: str) -> str:
    """The host name to announce: `<name>.local.`, with `.local` there exactly once.

    macOS already reports its host name as `<name>.local`; adding `.local.` to that announced
    `<name>.local.local.`, a name that resolves nowhere, so the app could find the server but not reach it.
    """
    if hostname.lower().endswith(".local"):
        hostname = hostname[: -len(".local")]
    return f"{hostname}.local."


def start(port: int = 8000) -> None:
    """Advertises the server, and keeps advertising it on the current address as the network changes."""
    global _port
    with _lock:
        if _zeroconf is not None:
            return
        _port = port
        _register(_local_ip())
    _stop.clear()
    threading.Thread(target=_watch, name="mdns-watch", daemon=True).start()
    atexit.register(stop)


def _watch() -> None:
    while not _stop.wait(WATCH_SECONDS):
        check_address()


def check_address() -> None:
    """Re-advertises on the current address if it has changed, or if the last attempt failed."""
    ip = _local_ip()
    with _lock:
        if _stop.is_set() or (ip == _ip and _zeroconf is not None):
            return
        log.warning("mDNS: address changed %s -> %s, re-advertising", _ip, ip)
        _close()
        try:
            _register(ip)
        except Exception:  # A network mid-change; try again next round.
            log.exception("mDNS: could not advertise on %s", ip)
            _close()


def _register(ip: str) -> None:
    global _zeroconf, _ip
    port = _port
    info = ServiceInfo(
        SERVICE_TYPE,
        SERVICE_NAME,
        addresses=[socket.inet_aton(ip)],
        port=port,
        properties={},
        server=server_name(socket.gethostname()),
    )

    # Scoped to just the LAN-facing interface: binding "all interfaces"
    # (zeroconf's default) also binds loopback, which on this dev machine
    # collides with other local mDNS responders (e.g. Lima, Chrome) that
    # already hold port 5353 there.
    _ip = ip
    _zeroconf = Zeroconf(interfaces=[ip])
    # allow_name_change: if another server (or an announcement that hasn't expired yet) already holds this name,
    # zeroconf picks "name (2)" instead of raising NonUniqueNameException and taking Django down with it. The app
    # finds the server by its service type, so the name itself doesn't matter.
    _zeroconf.register_service(info, allow_name_change=True)
    log.warning("mDNS: advertising %s on %s:%s", SERVICE_TYPE, ip, port)


def _close() -> None:
    global _zeroconf, _ip
    if _zeroconf is not None:
        try:
            _zeroconf.close()
        except Exception:
            log.exception("mDNS: error while closing")
        _zeroconf = None
    _ip = None


def stop() -> None:
    _stop.set()
    with _lock:
        _close()
