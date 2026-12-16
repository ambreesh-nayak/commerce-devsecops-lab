import {createServer} from "node:http";
import {Buffer} from "node:buffer";
const api = new URL(process.env.API_ORIGIN ?? "http://api:8081");
const allowed = new Set(["GET /readyz","GET /api/catalog","POST /api/orders"]);
const server = createServer(async (req,res) => {
  res.setHeader("Content-Type","application/json");
  if (req.method === "GET" && req.url === "/healthz") {res.end('{"status":"ok"}');return;}
  const path = req.url ?? "";
  if (!allowed.has(req.method + " " + path)) {res.writeHead(404).end('{"error":"Not found"}');return;}
  try {
    let bytes = 0;
    const parts: Buffer[] = [];
    if (req.method === "POST") for await (const raw of req) {
      const part = Buffer.isBuffer(raw) ? raw : Buffer.from(raw);
      bytes += part.length;
      if (bytes > 4096) {res.writeHead(413).end('{"error":"Request too large"}');return;}
      parts.push(part);
    }
    const type = req.headers["content-type"] ?? "application/octet-stream";
    const upstream = await fetch(new URL(path,api),{
      method:req.method,signal:AbortSignal.timeout(7000),redirect:"error",
      ...(req.method === "POST" ? {headers:{"content-type":type},body:new Uint8Array(Buffer.concat(parts))} : {}),
    });
    res.writeHead(upstream.status,{"Cache-Control":"no-store","X-Content-Type-Options":"nosniff"});
    res.end(await upstream.text());
  } catch {
    res.writeHead(502).end('{"error":"API temporarily unavailable"}');
  }
}).listen(Number(process.env.PORT ?? 8082),"0.0.0.0");

process.on("SIGTERM", () => {
  server.close(() => process.exit(0));
  setTimeout(() => process.exit(1), 28000).unref();
});
