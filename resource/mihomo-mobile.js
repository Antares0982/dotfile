// Clash Mi calls main with the phone's subscription. Nix supplies policy and renameRules.
function main(config) {
  const rules = renameRules.map(({ pattern, target }) => [new RegExp(pattern, "u"), target]);
  const nodes = config.proxies || [];
  const names = new Map();
  const counts = new Map();
  for (const { name } of nodes) {
    const stable = rules.reduce((value, [regex, target]) => value.replace(regex, target), name);
    names.set(name, stable);
    counts.set(stable, (counts.get(stable) || 0) + 1);
  }
  // Keep inline nodes individually selectable when two original names would merge.
  for (const [name, stable] of names) {
    if (counts.get(stable) > 1) names.set(name, name);
  }
  function renameReference(object, key) {
    if (object && names.has(object[key])) object[key] = names.get(object[key]);
  }
  for (const node of nodes) {
    node.name = names.get(node.name);
    renameReference(node, "dialer-proxy");
  }
  for (const listener of config.listeners || []) renameReference(listener, "proxy");
  for (const provider of Object.values(config["proxy-providers"] || {})) {
    renameReference(provider, "proxy");
    const override = provider.override || (provider.override = {});
    renameReference(provider, "dialer-proxy");
    renameReference(override, "dialer-proxy");
    override["proxy-name"] = (override["proxy-name"] || []).concat(renameRules);
  }
  return JSON.stringify({
    ...config,
    ...policy,
    profile: { ...config.profile, ...policy.profile },
    tun: { ...config.tun, ...policy.tun },
  });
}
