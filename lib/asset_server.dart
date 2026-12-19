// Removed on purpose.
//
// The bundled web tools used to be served from a loopback http server in this
// file. Android blocks cleartext http, so the tools are now served through a
// request interceptor on a real https origin instead - see
// lib/tool_webview.dart. Nothing imports this file; it can be deleted.
