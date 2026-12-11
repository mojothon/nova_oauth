"""OAuth 2.0 data models (Nova ORM).

Six tables cover the RFC 6749 authorization-server surface:

* ``oauth_clients`` — registered clients (id, secret hash, redirect
  allow-list, grant types, scope allow-list, confidential flag)
* ``oauth_codes`` — one-time authorization codes
* ``oauth_tokens`` — issued access tokens (opaque)
* ``oauth_refresh_tokens`` — refresh tokens
* ``oauth_consents`` — per (client, user) granted scopes
* ``oauth_users`` — built-in demo user table for the login page

Every struct follows the ``NovaModel`` pattern: an ``id`` primary key,
``table_name()``, ``values()`` and ``columns()``.  Enum-like string
fields store comma-separated lists (``redirect_uris``, ``grant_types``,
``scopes``).
"""

from std.python import Python, PythonObject

from nova.orm import NovaModel


struct OAuthClient(NovaModel, ImplicitlyCopyable):
    var id: Int
    var client_id: String
    var client_secret_hash: String
    var name: String
    var redirect_uris: String
    var grant_types: String
    var scopes: String
    var confidential: Int
    var created_at: Int

    def __init__(out self):
        self.id = 0
        self.client_id = ""
        self.client_secret_hash = ""
        self.name = ""
        self.redirect_uris = ""
        self.grant_types = "authorization_code,refresh_token,client_credentials"
        self.scopes = ""
        self.confidential = 1
        self.created_at = 0

    @staticmethod
    def table_name() -> String:
        return "oauth_clients"

    def values(self) raises -> PythonObject:
        var v = Python.list()
        _ = v.append(self.client_id)
        _ = v.append(self.client_secret_hash)
        _ = v.append(self.name)
        _ = v.append(self.redirect_uris)
        _ = v.append(self.grant_types)
        _ = v.append(self.scopes)
        _ = v.append(self.confidential)
        _ = v.append(self.created_at)
        return v

    @staticmethod
    def columns() raises -> PythonObject:
        var v = Python.list()
        _ = v.append("client_id")
        _ = v.append("client_secret_hash")
        _ = v.append("name")
        _ = v.append("redirect_uris")
        _ = v.append("grant_types")
        _ = v.append("scopes")
        _ = v.append("confidential")
        _ = v.append("created_at")
        return v


struct OAuthCode(NovaModel, ImplicitlyCopyable):
    var id: Int
    var code: String
    var client_id: String
    var user_id: Int
    var redirect_uri: String
    var scope: String
    var code_challenge: String
    var code_challenge_method: String
    var expires_at: Int
    var used: Int

    def __init__(out self):
        self.id = 0
        self.code = ""
        self.client_id = ""
        self.user_id = 0
        self.redirect_uri = ""
        self.scope = ""
        self.code_challenge = ""
        self.code_challenge_method = ""
        self.expires_at = 0
        self.used = 0

    @staticmethod
    def table_name() -> String:
        return "oauth_codes"

    def values(self) raises -> PythonObject:
        var v = Python.list()
        _ = v.append(self.code)
        _ = v.append(self.client_id)
        _ = v.append(self.user_id)
        _ = v.append(self.redirect_uri)
        _ = v.append(self.scope)
        _ = v.append(self.code_challenge)
        _ = v.append(self.code_challenge_method)
        _ = v.append(self.expires_at)
        _ = v.append(self.used)
        return v

    @staticmethod
    def columns() raises -> PythonObject:
        var v = Python.list()
        _ = v.append("code")
        _ = v.append("client_id")
        _ = v.append("user_id")
        _ = v.append("redirect_uri")
        _ = v.append("scope")
        _ = v.append("code_challenge")
        _ = v.append("code_challenge_method")
        _ = v.append("expires_at")
        _ = v.append("used")
        return v


struct OAuthToken(NovaModel, ImplicitlyCopyable):
    var id: Int
    var token: String
    var client_id: String
    var user_id: Int
    var scope: String
    var token_type: String
    var expires_at: Int
    var revoked: Int

    def __init__(out self):
        self.id = 0
        self.token = ""
        self.client_id = ""
        self.user_id = 0
        self.scope = ""
        self.token_type = "Bearer"
        self.expires_at = 0
        self.revoked = 0

    @staticmethod
    def table_name() -> String:
        return "oauth_tokens"

    def values(self) raises -> PythonObject:
        var v = Python.list()
        _ = v.append(self.token)
        _ = v.append(self.client_id)
        _ = v.append(self.user_id)
        _ = v.append(self.scope)
        _ = v.append(self.token_type)
        _ = v.append(self.expires_at)
        _ = v.append(self.revoked)
        return v

    @staticmethod
    def columns() raises -> PythonObject:
        var v = Python.list()
        _ = v.append("token")
        _ = v.append("client_id")
        _ = v.append("user_id")
        _ = v.append("scope")
        _ = v.append("token_type")
        _ = v.append("expires_at")
        _ = v.append("revoked")
        return v


struct OAuthRefresh(NovaModel, ImplicitlyCopyable):
    var id: Int
    var token: String
    var client_id: String
    var user_id: Int
    var scope: String
    var expires_at: Int
    var revoked: Int

    def __init__(out self):
        self.id = 0
        self.token = ""
        self.client_id = ""
        self.user_id = 0
        self.scope = ""
        self.expires_at = 0
        self.revoked = 0

    @staticmethod
    def table_name() -> String:
        return "oauth_refresh_tokens"

    def values(self) raises -> PythonObject:
        var v = Python.list()
        _ = v.append(self.token)
        _ = v.append(self.client_id)
        _ = v.append(self.user_id)
        _ = v.append(self.scope)
        _ = v.append(self.expires_at)
        _ = v.append(self.revoked)
        return v

    @staticmethod
    def columns() raises -> PythonObject:
        var v = Python.list()
        _ = v.append("token")
        _ = v.append("client_id")
        _ = v.append("user_id")
        _ = v.append("scope")
        _ = v.append("expires_at")
        _ = v.append("revoked")
        return v


struct OAuthConsent(NovaModel, ImplicitlyCopyable):
    var id: Int
    var client_id: String
    var user_id: Int
    var scopes: String
    var granted_at: Int

    def __init__(out self):
        self.id = 0
        self.client_id = ""
        self.user_id = 0
        self.scopes = ""
        self.granted_at = 0

    @staticmethod
    def table_name() -> String:
        return "oauth_consents"

    def values(self) raises -> PythonObject:
        var v = Python.list()
        _ = v.append(self.client_id)
        _ = v.append(self.user_id)
        _ = v.append(self.scopes)
        _ = v.append(self.granted_at)
        return v

    @staticmethod
    def columns() raises -> PythonObject:
        var v = Python.list()
        _ = v.append("client_id")
        _ = v.append("user_id")
        _ = v.append("scopes")
        _ = v.append("granted_at")
        return v


struct OAuthUser(NovaModel, ImplicitlyCopyable):
    var id: Int
    var username: String
    var password_hash: String
    var created_at: Int

    def __init__(out self):
        self.id = 0
        self.username = ""
        self.password_hash = ""
        self.created_at = 0

    @staticmethod
    def table_name() -> String:
        return "oauth_users"

    def values(self) raises -> PythonObject:
        var v = Python.list()
        _ = v.append(self.username)
        _ = v.append(self.password_hash)
        _ = v.append(self.created_at)
        return v

    @staticmethod
    def columns() raises -> PythonObject:
        var v = Python.list()
        _ = v.append("username")
        _ = v.append("password_hash")
        _ = v.append("created_at")
        return v
