#!/bin/bash
# Script Name: setup_and_launch_web_ui.sh
# Description: Prepares a Fedora/RHEL/CentOS Stream server for SentinelOne syslog
#              forwarding, creates a web-based syslog-ng configurator, and
#              launches a temporary web server (python3 http.server) to host it.
# Version: 1.2 - Clipboard copy works on HTTP (execCommand fallback)

set -e

# --- Step 1: Prepare Server and Firewall ---
echo "--- Preparing Server and Firewall ---"
sudo dnf update -y
sudo dnf install -y syslog-ng syslog-ng-http util-linux-user python3
sudo dnf remove -y rsyslog || true
sudo systemctl enable syslog-ng || true

echo "Configuring firewall..."
sudo firewall-cmd --add-service=syslog --permanent || true
sudo firewall-cmd --add-port=514/udp --permanent || true
sudo firewall-cmd --add-port=8080/tcp --permanent || true
sudo firewall-cmd --reload || true
echo "Firewall configured."

# --- Step 2: Create the Web UI HTML File ---
echo "--- Creating Web UI File (sentinelone_configurator.html) ---"
cat > sentinelone_configurator.html <<'EOF'
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>SentinelOne Syslog-ng Configurator</title>
<script src="https://cdn.tailwindcss.com"></script>
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700&family=JetBrains+Mono:wght@400;600&display=swap" rel="stylesheet">
<style>
  body { font-family: 'Inter', sans-serif; }
  pre, code, .mono { font-family: 'JetBrains Mono', ui-monospace, monospace; }
  .fade-in { animation: fadeIn .25s ease-in; }
  @keyframes fadeIn { from {opacity:0; transform: translateY(4px);} to {opacity:1; transform:none;} }
</style>
</head>
<body class="bg-gray-50 text-gray-800 min-h-screen">
<div class="max-w-5xl mx-auto p-6">
  <header class="mb-6">
    <h1 class="text-3xl font-bold text-gray-900">SentinelOne Syslog-ng Configurator</h1>
    <p class="text-gray-600 mt-1">Generate a multi-source <code class="mono bg-gray-200 px-1 rounded">syslog-ng</code> configuration that forwards logs to the SentinelOne HTTP Event Collector.</p>
  </header>

  <section class="bg-white rounded-xl shadow p-6 mb-6">
    <h2 class="text-lg font-semibold mb-3">Global Settings</h2>
    <div class="grid md:grid-cols-2 gap-4">
      <div>
        <label class="block text-sm font-medium text-gray-700 mb-1">SentinelOne Ingest Region</label>
        <select id="region" class="w-full border border-gray-300 rounded-lg px-3 py-2 focus:outline-none focus:ring-2 focus:ring-indigo-500">
          <option value="https://ingest.us1.sentinelone.net">US1 (ingest.us1.sentinelone.net)</option>
          <option value="https://ingest.eu1.sentinelone.net">EU1 (ingest.eu1.sentinelone.net)</option>
          <option value="https://ingest.ap.sentinelone.net">APAC (ingest.ap.sentinelone.net)</option>
          <option value="custom">Custom...</option>
        </select>
        <input id="customRegion" type="text" placeholder="https://ingest.example.sentinelone.net" class="hidden mt-2 w-full border border-gray-300 rounded-lg px-3 py-2 mono text-sm">
      </div>
      <div>
        <label class="block text-sm font-medium text-gray-700 mb-1">Syslog Listen Port (UDP)</label>
        <input id="port" type="number" value="514" min="1" max="65535" class="w-full border border-gray-300 rounded-lg px-3 py-2 focus:outline-none focus:ring-2 focus:ring-indigo-500">
      </div>
    </div>
  </section>

  <section class="mb-6">
    <div class="flex items-center justify-between mb-3">
      <h2 class="text-lg font-semibold">Source Groups</h2>
      <button id="addGroup" class="bg-indigo-600 hover:bg-indigo-700 text-white text-sm font-medium px-4 py-2 rounded-lg shadow-sm">+ Add Source Group</button>
    </div>
    <div id="groups" class="space-y-4"></div>
  </section>

  <div class="flex gap-3 mb-8">
    <button id="generate" class="bg-emerald-600 hover:bg-emerald-700 text-white font-semibold px-6 py-3 rounded-lg shadow">🚀 Generate Configuration</button>
    <button id="reset" class="bg-gray-200 hover:bg-gray-300 text-gray-800 font-medium px-4 py-3 rounded-lg">Reset</button>
  </div>

  <section id="output" class="hidden fade-in">
    <h2 class="text-2xl font-bold mb-4">Deployment Instructions</h2>

    <div class="bg-white rounded-xl shadow p-6 mb-4">
      <h3 class="font-semibold mb-2">A. Create the config file</h3>
      <p class="text-sm text-gray-600 mb-2">On your syslog server, run:</p>
      <div class="relative">
        <pre id="nanoCmd" class="mono bg-gray-900 text-gray-100 text-sm p-3 rounded-lg overflow-x-auto"></pre>
        <button data-target="nanoCmd" class="copy-btn absolute top-2 right-2 bg-gray-700 hover:bg-gray-600 text-gray-100 text-xs px-2 py-1 rounded">Copy</button>
      </div>
    </div>

    <div class="bg-white rounded-xl shadow p-6 mb-4">
      <h3 class="font-semibold mb-2">B. Paste this configuration</h3>
      <p class="text-sm text-gray-600 mb-2">Paste into the nano editor, then save with <kbd class="bg-gray-200 px-1 rounded">Ctrl+O</kbd>, <kbd class="bg-gray-200 px-1 rounded">Enter</kbd>, <kbd class="bg-gray-200 px-1 rounded">Ctrl+X</kbd>.</p>
      <div class="relative">
        <pre id="configOut" class="mono bg-gray-900 text-gray-100 text-xs p-3 rounded-lg overflow-x-auto max-h-[500px]"></pre>
        <button data-target="configOut" class="copy-btn absolute top-2 right-2 bg-gray-700 hover:bg-gray-600 text-gray-100 text-xs px-2 py-1 rounded">Copy</button>
      </div>
    </div>

    <div class="bg-white rounded-xl shadow p-6">
      <h3 class="font-semibold mb-2">C. Apply the configuration</h3>
      <p class="text-sm text-gray-600 mb-2">Validate and restart syslog-ng:</p>
      <div class="relative">
        <pre id="restartCmd" class="mono bg-gray-900 text-gray-100 text-sm p-3 rounded-lg overflow-x-auto"></pre>
        <button data-target="restartCmd" class="copy-btn absolute top-2 right-2 bg-gray-700 hover:bg-gray-600 text-gray-100 text-xs px-2 py-1 rounded">Copy</button>
      </div>
    </div>
  </section>
</div>

<template id="groupTpl">
  <div class="group-card bg-white rounded-xl shadow p-5 border border-gray-200">
    <div class="flex items-center justify-between mb-3">
      <h3 class="font-semibold text-gray-800">Source Group <span class="group-index"></span></h3>
      <button class="remove-group text-sm text-red-600 hover:text-red-700 font-medium">Remove</button>
    </div>
    <div class="grid md:grid-cols-2 gap-4">
      <div>
        <label class="block text-sm font-medium text-gray-700 mb-1">Group Name</label>
        <input type="text" class="g-name w-full border border-gray-300 rounded-lg px-3 py-2" placeholder="e.g. palo_alto_firewalls">
        <p class="text-xs text-gray-500 mt-1">Letters, numbers, underscores. Used as the syslog-ng object name.</p>
      </div>
      <div>
        <label class="block text-sm font-medium text-gray-700 mb-1">Sourcetype (Parser)</label>
        <input type="text" class="g-sourcetype w-full border border-gray-300 rounded-lg px-3 py-2 mono text-sm" placeholder="e.g. marketplace-paloaltonetworksfirewall-latest">
      </div>
      <div class="md:col-span-2">
        <label class="block text-sm font-medium text-gray-700 mb-1">Source IPs / CIDR ranges</label>
        <input type="text" class="g-ips w-full border border-gray-300 rounded-lg px-3 py-2 mono text-sm" placeholder="e.g. 192.168.1.10 10.0.0.0/24 172.16.5.0/23">
        <p class="text-xs text-gray-500 mt-1">Space-separated. IPv4 or CIDR.</p>
      </div>
      <div class="md:col-span-2">
        <label class="block text-sm font-medium text-gray-700 mb-1">SentinelOne API Key</label>
        <input type="password" class="g-key w-full border border-gray-300 rounded-lg px-3 py-2 mono text-sm" placeholder="Bearer token (will be stored only in this browser session)">
      </div>
    </div>
  </div>
</template>

<script>
(function(){
  const groupsEl = document.getElementById('groups');
  const tpl = document.getElementById('groupTpl');
  const regionSel = document.getElementById('region');
  const customRegion = document.getElementById('customRegion');

  regionSel.addEventListener('change', () => {
    customRegion.classList.toggle('hidden', regionSel.value !== 'custom');
  });

  function reindex(){
    [...groupsEl.querySelectorAll('.group-card')].forEach((el, i) => {
      el.querySelector('.group-index').textContent = '#' + (i+1);
    });
  }

  function addGroup(prefill){
    const node = tpl.content.firstElementChild.cloneNode(true);
    node.querySelector('.remove-group').addEventListener('click', () => {
      node.remove(); reindex();
    });
    if (prefill){
      node.querySelector('.g-name').value = prefill.name || '';
      node.querySelector('.g-sourcetype').value = prefill.sourcetype || '';
      node.querySelector('.g-ips').value = prefill.ips || '';
      node.querySelector('.g-key').value = prefill.key || '';
    }
    groupsEl.appendChild(node);
    reindex();
  }

  document.getElementById('addGroup').addEventListener('click', () => addGroup());
  document.getElementById('reset').addEventListener('click', () => {
    groupsEl.innerHTML = ''; addGroup();
    document.getElementById('output').classList.add('hidden');
  });

  // start with one empty group
  addGroup();

  function sanitize(name){ return (name || '').replace(/[^a-zA-Z0-9_]/g, '_'); }
  const IP_RE = /^\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}(\/\d{1,2})?$/;

  function baseUrl(){
    const v = regionSel.value === 'custom' ? customRegion.value.trim() : regionSel.value;
    return (v || 'https://ingest.us1.sentinelone.net').replace(/\/+$/, '') + '/services/collector/raw?sourcetype=';
  }

  function buildConfig(){
    const port = parseInt(document.getElementById('port').value, 10) || 514;
    const cards = [...groupsEl.querySelectorAll('.group-card')];
    const errors = [];
    const blocks = [];
    const base = baseUrl();

    cards.forEach((card, idx) => {
      const i = idx + 1;
      const rawName = card.querySelector('.g-name').value.trim();
      const name = sanitize(rawName);
      const ipsInput = card.querySelector('.g-ips').value.trim();
      const keyRaw = card.querySelector('.g-key').value.trim();
      const key = keyRaw.endsWith('/') ? keyRaw.slice(0, -1) : keyRaw;
      const st = card.querySelector('.g-sourcetype').value.trim();

      if (!name) { errors.push(`Group #${i}: name is required.`); return; }
      if (!st)   { errors.push(`Group #${i} (${rawName}): sourcetype is required.`); return; }
      if (!key)  { errors.push(`Group #${i} (${rawName}): API key is required.`); return; }

      const ips = ipsInput.split(/\s+/).filter(Boolean);
      const validIps = ips.filter(ip => IP_RE.test(ip));
      const invalidIps = ips.filter(ip => !IP_RE.test(ip));
      if (invalidIps.length) errors.push(`Group #${i} (${rawName}): invalid IP/CIDR: ${invalidIps.join(', ')}`);
      if (!validIps.length)  { errors.push(`Group #${i} (${rawName}): at least one valid IP/CIDR is required.`); return; }

      const filterExpr = validIps.map(ip => `netmask("${ip}")`).join(' or ');
      const url = base + encodeURIComponent(st);

      blocks.push(
`# Configuration for: ${rawName} (Source Group #${i})
filter f_${name}_${i}_ips {
  ${filterExpr};
};
destination d_sentinelone_${name}_${i} {
  http(
    url("${url}")
    headers("Authorization: Bearer ${key}", "Content-Type: text/plain")
    body("\${MESSAGE}")
    method("POST")
    content-compression("gzip")
    batch-lines(5000)
    batch-bytes(6000k)
    batch-timeout(10000)
    retries(1)
    workers(4)
  );
};
log {
  source(s_network_all);
  filter(f_${name}_${i}_ips);
  destination(d_sentinelone_${name}_${i});
  flags(final);
};
`);
    });

    if (errors.length) return { errors };

    const today = new Date().toISOString().slice(0,10);
    const header =
`# Syslog-ng configuration generated by SentinelOne Syslog-ng Configurator (web UI)
# Date: ${today}
#
# Main network source for all UDP syslog messages on port ${port}
source s_network_all {
  network(
    transport("udp")
    port(${port})
    flags(no-parse)
  );
};
`;
    return { config: header + '\n' + blocks.join('\n') };
  }

  document.getElementById('generate').addEventListener('click', () => {
    const res = buildConfig();
    const out = document.getElementById('output');
    if (res.errors){
      alert('Please fix the following:\n\n' + res.errors.join('\n'));
      return;
    }
    document.getElementById('nanoCmd').textContent = 'sudo nano /etc/syslog-ng/conf.d/sentinelone_multi_source.conf';
    document.getElementById('configOut').textContent = res.config;
    document.getElementById('restartCmd').textContent =
      'sudo syslog-ng --syntax-only && sudo systemctl restart syslog-ng && sudo systemctl status syslog-ng --no-pager';
    out.classList.remove('hidden');
    out.scrollIntoView({behavior:'smooth'});
  });

  // HTTP-safe copy (clipboard API requires HTTPS; fall back to execCommand)
  function copyText(text){
    if (navigator.clipboard && window.isSecureContext){
      return navigator.clipboard.writeText(text);
    }
    return new Promise((resolve, reject) => {
      const ta = document.createElement('textarea');
      ta.value = text;
      ta.style.position = 'fixed'; ta.style.left = '-9999px';
      document.body.appendChild(ta); ta.select();
      try { document.execCommand('copy') ? resolve() : reject(); }
      catch(e){ reject(e); }
      finally { document.body.removeChild(ta); }
    });
  }

  document.addEventListener('click', e => {
    const btn = e.target.closest('.copy-btn');
    if (!btn) return;
    const tgt = document.getElementById(btn.dataset.target);
    copyText(tgt.textContent).then(() => {
      const orig = btn.textContent;
      btn.textContent = 'Copied!';
      setTimeout(() => btn.textContent = orig, 1200);
    }).catch(() => { btn.textContent = 'Copy failed'; });
  });
})();
</script>
</body>
</html>
EOF
echo "HTML file created successfully."

# --- Step 3: Launch Web Server and Provide Instructions ---
IP_ADDR=$(hostname -I | awk '{print $1}')
if [ -z "$IP_ADDR" ]; then
    IP_ADDR="<your_server_ip>"
fi

echo ""
echo "========================================================================"
echo "  LAUNCHING WEB CONFIGURATOR"
echo "========================================================================"
echo ""
echo " The web UI is now running. Access it using the following URL:"
echo ""
echo "   -> http://${IP_ADDR}:8080/sentinelone_configurator.html"
echo ""
echo " Press CTRL+C in this terminal to stop the web server when you are done."
echo ""
python3 -m http.server 8080
