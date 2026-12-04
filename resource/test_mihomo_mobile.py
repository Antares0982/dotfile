#!/usr/bin/env python3
"""Usage: test_mihomo_mobile.py GENERATED_YAML PC_TEMPLATE_JSON (requires PyYAML and Node)."""

from functools import partial
from http.server import ThreadingHTTPServer
from pathlib import Path
import runpy
import json
import subprocess
import sys
import tempfile
from threading import Thread
from urllib.error import HTTPError
from urllib.request import Request, build_opener, ProxyHandler


def check_override(script, public):
    import yaml

    policy = yaml.safe_load(script.read_text())
    pc = json.loads(public.read_text())
    expected_keys = {
        "proxy-groups",
        "rule-providers",
        "rules",
        "dns",
        "mode",
        "profile",
        "tun",
    }
    if "ipv6" in pc:
        expected_keys.add("ipv6")
        assert policy.get("ipv6") == pc["ipv6"]
    assert set(policy) == expected_keys
    assert policy["proxy-groups"] == [
        g for g in pc["proxy-groups"] if g["name"] != "BENCH"
    ]
    assert policy["rules"] == pc["rules"]
    assert policy["rule-providers"] == pc["rule-providers"]
    assert policy["dns"] == pc["dns"]
    assert policy["mode"] == "rule" and policy["profile"]["store-selected"]
    assert policy["tun"] == {"enable": True}
    groups = {g["name"]: g for g in policy["proxy-groups"]}
    assert len(groups) == len(policy["proxy-groups"])
    targets = groups.keys() | {"DIRECT", "REJECT", "REJECT-DROP", "PASS", "COMPATIBLE"}
    for group in groups.values():
        choices = group.get("proxies", [])
        assert set(choices) <= targets
        if group.get("include-all"):
            assert group["empty-fallback"] == "REJECT"
            assert "use" not in group
        else:
            assert choices
            if "default-selected" in group:
                assert group["default-selected"] in choices
    for rule in policy["rules"]:
        fields = rule.split(",")
        target = fields[-2] if fields[-1] == "no-resolve" else fields[-1]
        assert target in targets
        if fields[0] == "RULE-SET":
            assert fields[1] in policy["rule-providers"]
    assert policy["rules"][-1].startswith("MATCH,")
    assert len({p["path"] for p in policy["rule-providers"].values()}) == len(
        policy["rule-providers"]
    )
    assert "sub-rules" not in pc
    assert [entry["port"] for entry in pc["listeners"]] == [
        pc["mixed-port"] + 1,
        pc["mixed-port"] + 2,
        17901,
    ]
    assert pc["listeners"][0]["proxy"] == "GLOBAL"
    return policy


def check_script(script, policy, pc):
    rules = pc["proxy-providers"]["subscription"]["override"]["proxy-name"]
    provider = {"type": "http", "url": "https://example.invalid/sub"}

    def apply(rate):
        name = f"Line 2|HY|{rate}🇯🇵"
        config = {
            "mixed-port": 12345,
            "tun": {"enable": False, "stack": "mixed"},
            "proxies": [
                {"name": name, "password": "0001"},
                {"name": "Line 2|IPv6|1🇯🇵", "dialer-proxy": name},
                {"name": "Line|2|backup"},
                {"name": "Twin|1🇯🇵"},
                {"name": "Twin|2🇯🇵"},
            ],
            "listeners": [{"proxy": name}],
            "proxy-providers": {"phone": provider},
            "rules": ["MATCH,DIRECT"],
        }
        runner = (
            script.read_text()
            + "\nprocess.stdout.write(main(JSON.parse(require('fs').readFileSync(0, 'utf8'))));"
        )
        result = subprocess.run(
            ["node", "-e", runner],
            input=json.dumps(config),
            text=True,
            capture_output=True,
            check=True,
        )
        return json.loads(result.stdout)

    output = apply("0.3")
    assert apply("0.6") == output
    assert {k: output[k] for k in policy} == policy | {
        "tun": policy["tun"] | {"stack": "mixed"}
    }
    assert output.keys() == policy.keys() | {
        "proxies",
        "proxy-providers",
        "mixed-port",
        "listeners",
    }
    assert output["mixed-port"] == 12345
    assert output["proxies"] == [
        {"name": "Line 2|HY🇯🇵", "password": "0001"},
        {"name": "Line 2|IPv6🇯🇵", "dialer-proxy": "Line 2|HY🇯🇵"},
        {"name": "Line|2|backup"},
        {"name": "Twin|1🇯🇵"},
        {"name": "Twin|2🇯🇵"},
    ]
    assert output["listeners"] == [{"proxy": "Line 2|HY🇯🇵"}]
    assert output["proxy-providers"] == {
        "phone": provider | {"override": {"proxy-name": rules}}
    }


def check_http(script, content_type):
    handler = runpy.run_path(str(Path(__file__).with_name("mihomo-mobile.py")))[
        "Handler"
    ]
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        served = root / script.name
        served.symlink_to(script.resolve())
        with ThreadingHTTPServer(
            ("127.0.0.1", 0), partial(handler, directory=tmp)
        ) as server:
            thread = Thread(target=server.serve_forever, daemon=True)
            thread.start()
            try:
                url = f"http://127.0.0.1:{server.server_port}"
                client = build_opener(ProxyHandler({}))
                request = Request(
                    url + "/" + script.name,
                    headers={
                        "If-Modified-Since": "Thu, 01 Jan 2099 00:00:00 GMT",
                    },
                )
                with client.open(request, timeout=5) as response:
                    assert response.status == 200
                    assert response.headers["Cache-Control"] == "no-store"
                    assert response.headers["Content-Type"] == content_type
                    assert response.read() == script.read_bytes()
                with client.open(
                    Request(request.full_url, method="HEAD"), timeout=5
                ) as response:
                    assert (
                        int(response.headers["Content-Length"]) == script.stat().st_size
                    )
                    assert response.read() == b""
                for path in ["/config.json", "/../etc/passwd", "/%2e%2e/etc/passwd"]:
                    try:
                        client.open(url + path, timeout=5)
                    except HTTPError as error:
                        assert error.code == 404
                    else:
                        raise AssertionError(f"Unexpected public file: {path}")
            finally:
                server.shutdown()
                thread.join()


if __name__ == "__main__":
    script, public = map(Path, sys.argv[1:3])
    policy = check_override(script, public)
    js = script.with_suffix(".js")
    check_script(js, policy, json.loads(public.read_text()))
    check_http(script, "application/yaml")
    check_http(js, "text/javascript")
    print(
        "PASS: shared routing and node names, subscription independence, HTTP freshness and file isolation"
    )
