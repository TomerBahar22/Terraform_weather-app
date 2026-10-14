"""Generates workflows/pipeline-analyser.json (the n8n workflow imported by bringup.sh).

Edit the workflow here, then run:  python3 k8s/n8n/build_pipeline_analyser.py
Keeping it as code makes the Code-node JavaScript and the prompt reviewable in git.

${GMAIL_USER} and ${ALERT_EMAIL_TO} are filled in by bringup.sh from ~/.n8n-agent.env.
Never use other ${UPPER_CASE} placeholders: bringup.sh treats them as variables.

Flow:
  Webhook (X-Webhook-Secret) -> Prepare -> Get build log (Jenkins) -> Extract errors
  -> Get repo files (GitLab, at the failing commit) -> Build prompt -> Ask Gemini
  -> Decide (guardrails) -> Open MR? -> yes: Create fix commit -> Open merge request
                                     -> Build email -> Send email (Gmail SMTP)
"""

import json
import pathlib
import uuid

JENKINS = "http://10.0.19.125:8080"  # controller's private IP: n8n runs inside the VPC
GITLAB_API = "http://10.0.17.18/api/v4"
GEMINI_MODEL = "gemini-2.5-flash"
MR_ENABLED_PROJECTS = ["tomer.bahar/weather"]  # the bot token only has access here

CREDS = {
    "webhook": {"httpHeaderAuth": {"id": "jenkins-webhook", "name": "Jenkins webhook secret"}},
    "jenkins": {"httpBasicAuth": {"id": "jenkins-api", "name": "Jenkins API"}},
    "gitlab": {"httpHeaderAuth": {"id": "gitlab-bot", "name": "GitLab bot token"}},
    "gemini": {"googlePalmApi": {"id": "gemini", "name": "Gemini API"}},
    "smtp": {"smtp": {"id": "gmail-smtp", "name": "Gmail SMTP"}},
}

SYSTEM_PROMPT = """You are a CI failure analyst for a small Python/Flask project built by Jenkins.
You get the log of the failing Jenkins stage and the relevant repository files at the failing commit.

Do this:
1. Analyse the log. Find the first real error, not the follow-up noise.
2. Identify the root cause and quote the log lines that prove it in "evidence".
3. Choose the category:
   - code: a bug in the application or its tests (lint error, failing test, syntax error)
   - config: a mistake in a project file (Jenkinsfile, requirements.txt, VERSION, Dockerfile)
   - infra: anything outside the repository (cluster, AWS, ECR, registry login, GitLab or
     Jenkins permissions, credentials, network)
   - flaky: a temporary problem (timeout, rate limit, network blip); a re-run would pass
   - unknown: the log is not enough to tell
4. Only if the category is code or config AND you are confident, propose a fix:
   - set fixable to true and put each changed file in "changes" with its COMPLETE new content
   - change as little as possible; keep the existing style; only edit files you were given
   - never touch secrets, credentials or deployment infrastructure
   - a failed "Build & Push" with an "already exists"/immutable tag error is fixed by bumping VERSION
Otherwise set fixable to false, leave "changes" empty, and explain in "suggested_fix" what a
human should do.

Be concrete and short. Never invent log lines or file contents."""

RESPONSE_SCHEMA = {
    "type": "object",
    "properties": {
        "failed_stage": {"type": "string"},
        "category": {"type": "string", "enum": ["code", "config", "infra", "flaky", "unknown"]},
        "root_cause": {"type": "string"},
        "evidence": {"type": "array", "items": {"type": "string"}},
        "confidence": {"type": "string", "enum": ["high", "medium", "low"]},
        "fixable": {"type": "boolean"},
        "suggested_fix": {"type": "string"},
        "commit_message": {"type": "string"},
        "changes": {
            "type": "array",
            "items": {
                "type": "object",
                "properties": {"file_path": {"type": "string"}, "content": {"type": "string"}},
                "required": ["file_path", "content"],
            },
        },
    },
    "required": ["failed_stage", "category", "root_cause", "evidence", "confidence",
                 "fixable", "suggested_fix", "commit_message", "changes"],
}

# ---------- Code node JavaScript ----------

PREPARE_JS = f"""
// Webhook payload from the Jenkinsfile post {{ failure }} block
const body = $input.first().json.body ?? {{}};
const branch = body.change_branch || body.branch || '';
if (branch.startsWith('ai-fix/')) return [];  // never analyse the agent's own fixes

// Jenkins and GitLab are reached on their private IPs (the ALB only allows the admin IP)
const buildPath = body.build_url ? new URL(body.build_url).pathname : '';
const repoMatch = (body.repo_url || '').match(/^https?:\\/\\/[^/]+\\/(.+?)(?:\\.git)?\\/?$/);
const projectPath = repoMatch ? repoMatch[1] : '';
if (!buildPath || !projectPath || !body.commit) {{
  throw new Error('webhook payload is missing build_url, repo_url or commit');
}}
return [{{ json: {{
  job: body.job, build: body.build, buildUrl: body.build_url,
  branch: body.branch, changeBranch: body.change_branch || '', changeTarget: body.change_target || '',
  commit: body.commit, imageTag: body.image_tag || '',
  logUrl: '{JENKINS}' + buildPath + 'consoleText',
  gitlabApi: '{GITLAB_API}',
  projectPath, projectId: encodeURIComponent(projectPath),
}} }}];
"""

EXTRACT_JS = r"""
// Keep only the failing stage's last lines, and list the repo files worth reading
const lines = String($input.first().json.data ?? '').split('\n');
const isError = (l) => /^ERROR:|script returned exit code|Finished: FAILURE/.test(l);
const errorAt = lines.findIndex(isError);
const end = errorAt >= 0 ? errorAt : lines.length - 1;
let stage = 'unknown';
let stageStart = 0;
for (let i = 0; i <= end; i++) {
  const m = lines[i].match(/^\[Pipeline\] \{ \((.+)\)$/);  // e.g. "[Pipeline] { (Lint)"
  if (m && !m[1].startsWith('Declarative')) { stage = m[1]; stageStart = i; }
}
const excerpt = lines
  .slice(Math.max(stageStart, end - 150), end + 3)
  .filter((l) => !l.startsWith('[Pipeline]'))
  .join('\n')
  .slice(-12000);

// files named in the log (pylint "app.py:12:4", pytest "tests/test_app.py::test_x", ...)
const mentioned = [...excerpt.matchAll(/((?:[\w.-]+\/)*[\w-]+\.(?:py|txt|ya?ml|json|html|toml|cfg|ini))\b/g)]
  .map((m) => m[1])
  .filter((f) => !f.startsWith('.') && !f.includes('site-packages') && !f.includes('dist-packages'));
// app.py is always sent: a failing test names the test file, but the bug is usually in the app
const files = [...new Set(['app.py', 'Jenkinsfile', 'VERSION', 'requirements.txt', 'Dockerfile', ...mentioned])].slice(0, 10);
return files.map((file) => ({ json: { file, stage, excerpt } }));
"""

BUILD_PROMPT_JS = f"""
const info = $('Prepare').first().json;
const wanted = $('Extract errors').all();
const files = [];
$input.all().forEach((item, i) => {{
  // same order as the requested files; missing files come back as 404 and are skipped
  if (item.json.statusCode === 200 && typeof item.json.body === 'string') {{
    files.push({{ path: wanted[i].json.file, content: item.json.body.slice(0, 30000) }});
  }}
}});
const {{ stage, excerpt }} = wanted[0].json;
const mr = info.changeBranch ? ` (merge request from ${{info.changeBranch}} into ${{info.changeTarget}})` : '';
const userText = [
  `Jenkins job: ${{info.job}} #${{info.build}}`,
  `Branch: ${{info.branch}}${{mr}}`,
  `Commit: ${{info.commit}}`,
  `Failed stage: ${{stage}}`,
  '',
  'Log of the failing stage (last lines):',
  excerpt,
  '',
  'Repository files at that commit:',
  ...files.map((f) => `=== FILE: ${{f.path}} ===\\n${{f.content}}`),
].join('\\n');
return [{{ json: {{
  files: files.map((f) => f.path),
  request: {{
    system_instruction: {{ parts: [{{ text: {json.dumps(SYSTEM_PROMPT)} }}] }},
    contents: [{{ role: 'user', parts: [{{ text: userText }}] }}],
    generationConfig: {{
      temperature: 0.2,
      maxOutputTokens: 32768,
      responseMimeType: 'application/json',
      responseSchema: {json.dumps(RESPONSE_SCHEMA)},
    }},
  }},
}} }}];
"""

DECIDE_JS = f"""
// Guardrails: an MR is opened only for confident code/config fixes in an enabled repo
const info = $('Prepare').first().json;
const known = $('Build prompt').first().json.files;
const parts = $input.first().json.candidates?.[0]?.content?.parts ?? [];
const text = parts.map((p) => p.text ?? '').join('');
let a;
try {{
  a = JSON.parse(text);
}} catch (e) {{
  a = {{ failed_stage: 'unknown', category: 'unknown', root_cause: 'The model did not return valid JSON.',
        evidence: [], confidence: 'low', fixable: false, suggested_fix: text.slice(0, 2000),
        commit_message: '', changes: [] }};
}}
const blocked = /(^|\\/)\\.env|secret|credential|password|\\.pem$|\\.key$/i;
// only files the model was actually shown may change: no blind rewrites, no new files
const proposed = a.changes ?? [];
const changes = proposed
  .filter((c) => typeof c.content === 'string' && known.includes(c.file_path) && !blocked.test(c.file_path))
  .slice(0, 3);
const dropped = proposed.filter((c) => !changes.includes(c)).map((c) => c.file_path);

const reasons = [];
if (!a.fixable) reasons.push('the analysis says this is not fixable with a code change');
if (!['code', 'config'].includes(a.category)) reasons.push(`category is "${{a.category}}"`);
if (a.confidence === 'low') reasons.push('confidence is low');
if (!changes.length) reasons.push('no file changes were proposed');
if (dropped.length) reasons.push(`changes to files it was not shown (or not allowed) were refused: ${{dropped.join(', ')}}`);
if (!{json.dumps(MR_ENABLED_PROJECTS)}.includes(info.projectPath)) reasons.push(`automatic MRs are not enabled for ${{info.projectPath}}`);
if (changes.some((c) => c.content.length > 60000)) reasons.push('the change is too large');
const openMr = reasons.length === 0;

const source = info.changeBranch || info.branch;
const target = info.changeTarget || info.branch;
const fixBranch = `ai-fix/${{source.replace(/[^\\w.-]+/g, '-')}}-${{info.build}}`;
const title = `AI fix: ${{info.job}} #${{info.build}}: ${{(a.root_cause || '').slice(0, 80)}}`;
const description = [
  '**Created by the pipeline analyser agent. Review before merging; the agent cannot merge.**',
  '',
  `Failed build: ${{info.buildUrl}} (stage: ${{a.failed_stage}})`,
  '',
  `**Root cause** (${{a.category}}, confidence ${{a.confidence}}): ${{a.root_cause}}`,
  '',
  '**Evidence**',
  '```',
  ...(a.evidence ?? []),
  '```',
  '',
  `**Fix:** ${{a.suggested_fix}}`,
].join('\\n');

return [{{ json: {{
  ...a, changes, openMr, skipReason: reasons.join('; '), fixBranch, target,
  commitBody: {{
    branch: fixBranch,
    start_sha: info.commit,  // creates the branch from the failing commit
    commit_message: a.commit_message || `fix: ${{info.job}} #${{info.build}}`,
    actions: changes.map((c) => ({{
      action: 'update',
      file_path: c.file_path,
      content: c.content,
    }})),
  }},
  mrBody: {{ source_branch: fixBranch, target_branch: target, title, description, remove_source_branch: true }},
}} }}];
"""

BUILD_EMAIL_JS = r"""
const info = $('Prepare').first().json;
const d = $('Decide').first().json;
const esc = (s) => String(s ?? '').replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));

let mrUrl = '';
let mrProblem = '';
if (d.openMr) {
  try {
    const commit = $('Create fix commit').first().json;
    if (commit.error) mrProblem = 'creating the fix commit failed: ' + JSON.stringify(commit.error).slice(0, 400);
  } catch (e) { mrProblem = 'the fix commit step did not run'; }
  if (!mrProblem) {
    try {
      const mr = $('Open merge request').first().json;
      if (mr.web_url) mrUrl = mr.web_url;
      else mrProblem = 'opening the merge request failed: ' + JSON.stringify(mr.error ?? mr).slice(0, 400);
    } catch (e) { mrProblem = 'the merge request step did not run'; }
  }
}

let fixHtml;
if (mrUrl) {
  fixHtml = `<p><b>Merge request (pending your approval):</b> <a href="${esc(mrUrl)}">${esc(mrUrl)}</a><br>`
    + `Changed: ${d.changes.map((c) => `<code>${esc(c.file_path)}</code>`).join(', ')}</p>`;
} else if (mrProblem) {
  fixHtml = `<p><b>A fix was prepared but the MR could not be opened:</b> ${esc(mrProblem)}</p>`;
} else {
  fixHtml = `<p><b>No merge request:</b> ${esc(d.skipReason)}.</p>`;
}

const html = `
<h2>${esc(info.job)} #${esc(info.build)} failed</h2>
<p><a href="${esc(info.buildUrl)}">Open the build in Jenkins</a> · branch <code>${esc(info.branch)}</code>
 · commit <code>${esc(String(info.commit).slice(0, 8))}</code> · stage <b>${esc(d.failed_stage)}</b></p>
<h3>Root cause</h3>
<p><b>${esc(d.category)}</b> (confidence ${esc(d.confidence)}): ${esc(d.root_cause)}</p>
<h3>Evidence</h3>
<pre style="background:#f4f4f4;padding:8px;white-space:pre-wrap">${esc((d.evidence ?? []).join('\n'))}</pre>
<h3>Suggested fix</h3>
<p>${esc(d.suggested_fix)}</p>
${fixHtml}
<p style="color:#888">Pipeline analyser agent (n8n + Gemini). It never merges; review the MR in GitLab.</p>`;

const outcome = mrUrl ? 'fix MR opened' : 'no MR';
const subject = `[CI] ${info.job} #${info.build} failed: ${d.category}, ${outcome}`;
return [{ json: { subject, html } }];
"""

# ---------- nodes ----------


def node(name, type_, version, x, y, parameters, credentials=None, **extra):
    n = {"id": str(uuid.uuid5(uuid.NAMESPACE_URL, f"pipeline-analyser/{name}")), "name": name,
         "type": type_, "typeVersion": version, "position": [x, y], "parameters": parameters}
    if credentials:
        n["credentials"] = credentials
    n.update(extra)
    return n


def code(name, x, y, js):
    return node(name, "n8n-nodes-base.code", 2, x, y, {"mode": "runOnceForAllItems", "jsCode": js.strip()})


def http(name, x, y, parameters, credentials=None, **extra):
    return node(name, "n8n-nodes-base.httpRequest", 4.2, x, y, parameters, credentials, **extra)


TEXT_RESPONSE = {"response": {"response": {"responseFormat": "text", "fullResponse": True, "neverError": True}}}
GITLAB_AUTH = {"authentication": "genericCredentialType", "genericAuthType": "httpHeaderAuth"}

nodes = [
    node("Jenkins failure webhook", "n8n-nodes-base.webhook", 2, 0, 0,
         {"httpMethod": "POST", "path": "jenkins-failure", "authentication": "headerAuth",
          "responseMode": "onReceived", "options": {}},
         CREDS["webhook"], webhookId=str(uuid.uuid5(uuid.NAMESPACE_URL, "pipeline-analyser/webhook"))),
    code("Prepare", 220, 0, PREPARE_JS),
    http("Get build log", 440, 0,
         {"method": "GET", "url": "={{ $json.logUrl }}",
          "authentication": "genericCredentialType", "genericAuthType": "httpBasicAuth",
          "options": {"response": {"response": {"responseFormat": "text"}}}},
         CREDS["jenkins"], retryOnFail=True, maxTries=3, waitBetweenTries=5000),
    code("Extract errors", 660, 0, EXTRACT_JS),
    http("Get repo files", 880, 0,
         {"method": "GET",
          "url": "={{ $('Prepare').first().json.gitlabApi }}/projects/{{ $('Prepare').first().json.projectId }}"
                 "/repository/files/{{ encodeURIComponent($json.file) }}/raw?ref={{ $('Prepare').first().json.commit }}",
          **GITLAB_AUTH, "options": TEXT_RESPONSE},
         CREDS["gitlab"]),
    code("Build prompt", 1100, 0, BUILD_PROMPT_JS),
    http("Ask Gemini", 1320, 0,
         {"method": "POST",
          "url": f"https://generativelanguage.googleapis.com/v1beta/models/{GEMINI_MODEL}:generateContent",
          "authentication": "predefinedCredentialType", "nodeCredentialType": "googlePalmApi",
          "sendBody": True, "specifyBody": "json", "jsonBody": "={{ JSON.stringify($json.request) }}",
          "options": {"timeout": 180000}},
         CREDS["gemini"], retryOnFail=True, maxTries=3, waitBetweenTries=5000),
    code("Decide", 1540, 0, DECIDE_JS),
    node("Open MR?", "n8n-nodes-base.if", 2, 1760, 0,
         {"conditions": {"options": {"caseSensitive": True, "leftValue": "", "typeValidation": "strict"},
                         "conditions": [{"id": str(uuid.uuid5(uuid.NAMESPACE_URL, "pipeline-analyser/if")),
                                         "leftValue": "={{ $json.openMr }}", "rightValue": True,
                                         "operator": {"type": "boolean", "operation": "true", "singleValue": True}}],
                         "combinator": "and"},
          "options": {}}),
    http("Create fix commit", 1980, -120,
         {"method": "POST",
          "url": "={{ $('Prepare').first().json.gitlabApi }}/projects/{{ $('Prepare').first().json.projectId }}/repository/commits",
          **GITLAB_AUTH, "sendBody": True, "specifyBody": "json",
          "jsonBody": "={{ JSON.stringify($json.commitBody) }}", "options": {}},
         CREDS["gitlab"], onError="continueRegularOutput"),
    http("Open merge request", 2200, -120,
         {"method": "POST",
          "url": "={{ $('Prepare').first().json.gitlabApi }}/projects/{{ $('Prepare').first().json.projectId }}/merge_requests",
          **GITLAB_AUTH, "sendBody": True, "specifyBody": "json",
          "jsonBody": "={{ JSON.stringify($('Decide').first().json.mrBody) }}", "options": {}},
         CREDS["gitlab"], onError="continueRegularOutput"),
    code("Build email", 2420, 0, BUILD_EMAIL_JS),
    node("Send email", "n8n-nodes-base.emailSend", 2.1, 2640, 0,
         {"fromEmail": "Pipeline analyser <${GMAIL_USER}>", "toEmail": "${ALERT_EMAIL_TO}",
          "subject": "={{ $json.subject }}", "emailFormat": "html", "html": "={{ $json.html }}",
          "options": {"appendAttribution": False}},
         CREDS["smtp"]),
]


def link(*names):
    return {"main": [[{"node": n, "type": "main", "index": 0} for n in names]]}


connections = {
    "Jenkins failure webhook": link("Prepare"),
    "Prepare": link("Get build log"),
    "Get build log": link("Extract errors"),
    "Extract errors": link("Get repo files"),
    "Get repo files": link("Build prompt"),
    "Build prompt": link("Ask Gemini"),
    "Ask Gemini": link("Decide"),
    "Decide": link("Open MR?"),
    "Open MR?": {"main": [[{"node": "Create fix commit", "type": "main", "index": 0}],
                          [{"node": "Build email", "type": "main", "index": 0}]]},
    "Create fix commit": link("Open merge request"),
    "Open merge request": link("Build email"),
    "Build email": link("Send email"),
}

workflow = {
    "id": "pipelineAnalyser",
    "name": "Pipeline analyser agent",
    "active": False,  # bringup's import publishes it
    "versionId": str(uuid.uuid5(uuid.NAMESPACE_URL, "pipeline-analyser/version")),
    "settings": {"executionOrder": "v1"},
    "nodes": nodes,
    "connections": connections,
    "pinData": {},
}

out = pathlib.Path(__file__).parent / "workflows" / "pipeline-analyser.json"
out.write_text(json.dumps(workflow, indent=2) + "\n")
print(f"wrote {out}")
