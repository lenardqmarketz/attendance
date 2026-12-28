#!/bin/bash
# Update: kusang nagre-refresh ang name at status habang bukas ang app
set -euo pipefail
python3 - <<'PY'
def edit(path, pairs):
    s = open(path, encoding='utf-8').read()
    for a, b in pairs:
        assert s.count(a) == 1, (path, a, s.count(a))
        s = s.replace(a, b)
    open(path, 'w', encoding='utf-8').write(s)
edit('app.js', [
 ("  show('home');\n  renderHome();\n", "  show('home');\n  renderHome();\n  refreshMe();\n"),
 ("  if (!session) return;\n  try {\n    const me = await api('me', { empNo: session.empNo, token: session.token });\n",
  "  if (!session) return;\n  const mine = session;\n  try {\n    const me = await api('me', { empNo: mine.empNo, token: mine.token });\n    // Huwag gamitin ang lumang sagot kung may bagong record o nag-logout habang naghihintay\n    if (session !== mine) return;\n"),
 ("  } catch (err) {\n    if (err.code === 'AUTH' || err.code === 'INACTIVE') {\n      // Hindi",
  "  } catch (err) {\n    if (session !== mine) return;\n    if (err.code === 'AUTH' || err.code === 'INACTIVE') {\n      // Hindi"),
 ("setInterval(tick, 1000);\n", "setInterval(tick, 1000);\nsetInterval(() => { if (current === 'home' && !document.hidden) refreshMe(); }, 300000);\n"),
 ("if (read(QUEUE, []).length) sync(); else refreshMe();", "if (read(QUEUE, []).length) sync();")])
edit('sw.js', [('face-attendance-v4', 'face-attendance-v5')])
PY
rm -f setup.sh
