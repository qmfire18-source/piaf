// Adds or removes the four Piaf hooks in ~/.claude/settings.json, next to the ones already there. Keeps a copy of the file first.
//   osascript -l JavaScript hook/settings.js add|remove
ObjC.import("Foundation")
function run(a) {
  const env = $.NSProcessInfo.processInfo.environment.js, home = (env.PIAF_HOME || env.HOME).js, f = $(home + "/.claude/settings.json").stringByResolvingSymlinksInPath.js, fm = $.NSFileManager.defaultManager
  const text = fm.fileExistsAtPath(f) ? $.NSString.stringWithContentsOfFileEncodingError(f, $.NSUTF8StringEncoding, null).js : "{}"
  const s = JSON.parse(text), h = s.hooks || {}, cmd = '"' + home + '/Library/Application Support/Piaf/piaf-hook.sh" '
  for (const e of Object.keys(h)) {
    h[e] = h[e].map(g => Object.assign({}, g, { hooks: (g.hooks || []).filter(x => !(x.command || "").includes("piaf-hook.sh")) })).filter(g => g.hooks.length)
    if (!h[e].length) delete h[e]
  }
  if (a[0] === "add") {
    const add = (e, x) => (h[e] = h[e] || []).push({ hooks: [Object.assign({ type: "command" }, x)] })
    add("PostToolUse", { command: cmd + "tool", timeout: 10 })
    // StopFailure: the turn ended on an error, such as the usage limit. « Stop » does not run then, and no one would be listening any more
    for (const e of ["Stop", "StopFailure", "SessionStart"]) add(e, { command: cmd + "wait", asyncRewake: true, timeout: 86400 })
  }
  if (Object.keys(h).length) s.hooks = h; else delete s.hooks
  const write = (t, p) => $(t).writeToFileAtomicallyEncodingError(p, true, $.NSUTF8StringEncoding, null)
  if (fm.fileExistsAtPath(f) && !text.includes("piaf-hook.sh")) write(text, f + ".before-piaf")  // the file as it was before Piaf
  return write(JSON.stringify(s, null, 2) + "\n", f) ? "ok" : "could not write " + f
}
