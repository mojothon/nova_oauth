"""Token and secret helpers.

Opaque random tokens (from ``nova.core.rand.random_hex``) are stored
hashed-free in the database — they are high-entropy secrets by
construction.  Client secrets are hashed with ``nova.security``
(bcrypt).  PKCE verification implements both ``plain`` and ``S256``
methods per RFC 7636.
"""

from std.python import Python, PythonObject

from nova.core.rand import constant_time_compare, random_hex
from nova.security import hash_password, verify_password


def new_random(n_bytes: Int = 32) raises -> String:
    """Return a fresh opaque token (64 hex chars by default)."""
    return random_hex(n_bytes)


def hash_secret(plain: String) raises -> String:
    """Hash a client secret for storage."""
    return hash_password(plain)


def verify_secret(plain: String, hashed: String) raises -> Bool:
    """Constant-time verify of a client secret against its stored hash."""
    if hashed == "":
        return False
    return verify_password(plain, hashed)


def pkce_challenge(code_verifier: String) raises -> String:
    """RFC 7636 S256 challenge for a code verifier."""
    var hashlib = Python.import_module("hashlib")
    var base64 = Python.import_module("base64")
    var pv: PythonObject = code_verifier
    var digest = hashlib.sha256(pv.encode("utf-8")).digest()
    var challenge = base64.urlsafe_b64encode(digest).decode("utf-8").rstrip("=")
    return String(challenge)


def pkce_verify(code_verifier: String, challenge: String, method: String) raises -> Bool:
    """Verify a code verifier against the stored challenge."""
    if method == "plain" or method == "":
        return constant_time_compare(code_verifier, challenge)
    if method == "S256":
        return constant_time_compare(pkce_challenge(code_verifier), challenge)
    return False
