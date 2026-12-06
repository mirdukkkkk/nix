{ writers, python3Packages }:
writers.writePython3Bin "searxng-mcp" {
  libraries = with python3Packages; [
    beautifulsoup4
    httpx
    # Pin to the v1 SDK: searxng_mcp.py uses the v1 API
    # (mcp.server.fastmcp.FastMCP). nixpkgs' `mcp` is now 2.x, where FastMCP
    # was renamed to MCPServer.
    mcp_1
  ];
  flakeIgnore = [ "E501" ];
} (builtins.readFile ./searxng_mcp.py)
