// Guards the Sulduz Server Team fix for the duplicated-inbound bug:
// getConfigEndpointKey() must give every config its own identity, otherwise
// the live-refresh step copies one inbound over all the others.
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const { TextDecoder } = require("util");

const html = fs.readFileSync(path.join(__dirname, "..", "src", "theme", "index.html"), "utf8");
const start = html.indexOf("function decodeVmessConfig");
const end = html.indexOf("function decodeConfigRemark");
if (start < 0 || end <= start) {
  throw new Error("could not extract the endpoint key helpers from the template");
}

const context = { URL, atob, Uint8Array, TextDecoder, JSON, String, Object };
vm.createContext(context);
vm.runInContext(html.slice(start, end), context);
const { getConfigEndpointKey } = context;

const uuid = "8e996e32-40ca-42a1-a905-0b70eed84e5c";
const ws = (host, pathValue, remark) =>
  `vless://${uuid}@${host}:443?alpn=http%2F1.1&encryption=none&fp=firefox&host=${host}` +
  `&path=${encodeURIComponent(pathValue)}&security=tls&sni=${host}&type=ws#${encodeURIComponent(remark)}`;

const vmessLink =
  "vmess://" +
  Buffer.from(
    JSON.stringify({
      v: "2",
      ps: "FI vmess",
      add: "dl2.sulduzserver.ir",
      port: "35021",
      id: uuid,
      aid: "0",
      net: "tcp",
      path: "/",
      tls: "",
    })
  ).toString("base64");

const links = [
  ws("rocket.net", "/?ed=1024", "WS FI"),
  ws("rocket.net", "/status-web", "103 backup"),
  ws("rocket.net", "/ws88-status", "Status1"),
  ws("rocket.net", "/c104-test", "trial"),
  `vless://${uuid}@cinfu.com:443?encryption=none&fp=firefox&host=web20.example&path=%2F%3Fed%3D1024` +
    `&security=tls&sni=web20.example&type=ws#WS%20DE`,
  `vless://${uuid}@sr2.sulduznet.ir:35121?encryption=none&security=reality&sni=cinfu.com&type=tcp#Finland`,
  vmessLink,
];

const keys = links.map(getConfigEndpointKey);

keys.forEach((key, index) => {
  if (!key) throw new Error(`config ${index} produced an empty endpoint key`);
});

const unique = new Set(keys);
if (unique.size !== keys.length) {
  throw new Error(
    `endpoint keys collided: ${keys.length} configs produced ${unique.size} keys — ` +
      "inbound names would overwrite each other on the subscription page"
  );
}

if (getConfigEndpointKey(links[0]) !== getConfigEndpointKey(links[0])) {
  throw new Error("endpoint keys are not stable");
}
if (getConfigEndpointKey("not-a-link") !== "") {
  throw new Error("a malformed config must produce an empty key");
}

// The old upstream key would have been "vless:443" for the first five links.
const legacyKey = (value) => {
  const protocol = (value.split("://")[0] || "").toLowerCase();
  try {
    return protocol + ":" + (new URL(value).port || "");
  } catch (error) {
    return protocol + ":";
  }
};
if (new Set(links.slice(0, 5).map(legacyKey)).size !== 1) {
  throw new Error("the regression fixture no longer describes the upstream bug");
}

console.log(`validated ${keys.length} distinct endpoint keys (upstream produced ${new Set(links.map(legacyKey)).size})`);
