import pathlib
p = pathlib.Path("/workspace/pill-case/project.yml")
s = p.read_text()
s = s.replace('MARKETING_VERSION: "0.1.0"', 'MARKETING_VERSION: "0.1.1"').replace('CURRENT_PROJECT_VERSION: "1"', 'CURRENT_PROJECT_VERSION: "2"')
p.write_text(s)

w = pathlib.Path("/workspace/pill-case/.github/workflows/build.yml")
t = w.read_text()
old_pick_start = t.index("      - name: Pick available iPhone Simulator")
old_pick_end = t.index("      - name: Run unit tests on iOS Simulator")
pick = """      - name: Pick simulators
        id: sim
        run: |
          xcrun simctl list devices available
          python3 - <<'PY' >> "$GITHUB_OUTPUT"
          import json, subprocess
          data = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"]))
          phones, pads = [], []
          for runtime, devs in sorted(data.get("devices", {}).items(), reverse=True):
              if "iOS" not in runtime:
                  continue
              for d in devs:
                  if not d.get("isAvailable"):
                      continue
                  n = d.get("name", "")
                  if "iPhone" in n:
                      phones.append((n, d["udid"]))
                  elif "iPad" in n:
                      pads.append((n, d["udid"]))
              if phones:
                  break
          def pick(lst, prefs):
              for pref in prefs:
                  for n, u in lst:
                      if pref in n:
                          return u
              return lst[0][1] if lst else ""
          print("udid=" + pick(phones, ["iPhone 17 Pro", "iPhone 16 Pro", "Pro"]))
          print("narrow=" + pick(phones, ["iPhone SE", "16e", "iPhone 17e", "iPhone 17"]))
          print("ipad=" + pick(pads, ["iPad mini", "iPad (A16)", "iPad"]))
          PY
          cat "$GITHUB_OUTPUT"

"""
t = t[:old_pick_start] + pick + t[old_pick_end:]
t = t.replace("          xcodebuild test ", "          mkdir -p screenshots-ci\n          TEST_RUNNER_SNAPSHOT_DIR=\"$PWD/screenshots-ci\" xcodebuild test ", 1)
anchor = "          ls -lh screenshots-ci\n"
extra = """          ls -lh screenshots-ci

          # Narrow phone (front-screen stand-in) and iPad (inner-screen stand-in)
          for pair in "narrow:NARROW" "ipad:IPAD"; do
            NAME="\${pair%%:*}"
            DEV="\${pair#*:}"
            [ -z "$DEV" ] && continue
            xcrun simctl boot "$DEV" || true
            xcrun simctl bootstatus "$DEV" -b
            xcrun simctl ui "$DEV" appearance dark || true
            xcrun simctl install "$DEV" "$APP_PATH" || true
            xcrun simctl launch "$DEV" com.blackelixer.pillcase --screenshot-open-lid || true
            sleep 3
            xcrun simctl io "$DEV" screenshot "screenshots-ci/sim-$NAME.png" || true
            xcrun simctl shutdown "$DEV" || true
          done
          ls -lh screenshots-ci
"""
extra = extra.replace("NARROW", "\${{ steps.sim.outputs.narrow }}").replace("IPAD", "\${{ steps.sim.outputs.ipad }}")
assert anchor in t
t = t.replace(anchor, extra, 1)
w.write_text(t)
print("ok")
