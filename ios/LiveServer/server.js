import { service } from "./service.js";
const {
  OPENAI_API_KEY: key,
  PERCEPTA_PASS: pass,
  PERCEPTA_SECONDS: limit,
  PERCEPTA_DATABASE: file = "time.sqlite",
} = process.env;
service({ key, pass, limit, file }).listen(
  Number(process.env.PORT || 8092),
  "127.0.0.1",
);
