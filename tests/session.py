"""Exercise the Appium server, on-device UiAutomator2 and ADB forwarding together."""
import json
import os
import time
from urllib import error, request
from xml.etree import ElementTree

BASE = f"http://127.0.0.1:{os.getenv('APPIUM_PORT', '4723')}"


def call(path, body=None, method=None, timeout=120):
    req = request.Request(
        BASE + path,
        data=json.dumps(body).encode() if body is not None else None,
        headers={"Content-Type": "application/json"},
        method=method,
    )
    try:
        with request.urlopen(req, timeout=timeout) as response:
            return json.load(response)["value"]
    except error.HTTPError as exc:
        raise RuntimeError(f"{path} failed: {exc.read().decode()[:1600]}") from exc


def main():
    if not call("/status", timeout=5)["ready"]:
        raise RuntimeError("The Appium server is not ready")
    caps = {
        "platformName": "Android",
        "appium:automationName": "UiAutomator2",
        "appium:appPackage": "com.android.settings",
        "appium:appActivity": ".Settings",
        "appium:noReset": True,
        "appium:forceAppLaunch": True,
        "appium:appWaitActivity": "*",
    }
    if os.getenv("ANDROID_SERIAL"):
        caps["appium:udid"] = os.environ["ANDROID_SERIAL"]
    session = call("/session", {"capabilities": {"alwaysMatch": caps}})
    path = "/session/" + session["sessionId"]
    try:
        for _ in range(10):
            root = ElementTree.fromstring(call(path + "/source"))
            if any(n.get("package") == "com.android.settings" for n in root.iter()):
                print("PASS  Opened Android Settings and read its UI with UiAutomator2.")
                return
            time.sleep(1)
        raise RuntimeError("Android Settings never appeared in the UI hierarchy")
    finally:
        call(path, method="DELETE")


if __name__ == "__main__":
    main()
