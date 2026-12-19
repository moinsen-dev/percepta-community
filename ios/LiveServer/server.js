import { service } from "./service.js";
const {
  OPENAI_API_KEY: key,
  PERCEPTA_PASS: pass,
  PERCEPTA_SECONDS: limit,
  PERCEPTA_DATABASE: file = "time.sqlite",
} = process.env;
process.umask(0o077);
service({
  key,
  pass,
  limit,
  file,
  toolLimit: Number(process.env.PERCEPTA_TOOL_LIMIT || 0),
  owner: process.env.PERCEPTA_TAILNET_OWNER,
}).listen(Number(process.env.PORT || 8092), "127.0.0.1");
