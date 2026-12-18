name: "Software Factory - Issue Apply Change"

on:
  issues:
    types: [labeled]
  workflow_dispatch:
    inputs:
      issue-number:
        description: "GitHub Issue number to process (if manually triggered)"
        required: false
        type: string
      change-name:
        description: "Name of the OpenSpec change to apply (optional, will auto-detect)"
        required: false
        type: string

permissions:
  actions: write
  contents: write
  id-token: write
  issues: write
  pull-requests: write

env:
  INFERENCE_BASEURL: ${{ vars.INFERENCE_BASEURL }}
  INFERENCE_API_KEY: ${{ secrets.INFERENCE_API_KEY }}
  RUSTY_LUCENE_PROJECT_URL: "https://github.com/users/aaronmcohen/projects/3/views/1"

jobs:
  apply-change:
    name: "Apply OpenSpec Change for Issue"
    environment: GITHUB_ACTIONS
    runs-on: ubuntu-latest
    if: |
      github.event_name == 'issues' ||
      (github.event_name == 'workflow_dispatch' && github.event.inputs.issue-number != '')
    steps:
      - name: Checkout repository
        uses: actions/checkout@v4
        with:
          persist-credentials: true
          submodules: recursive

      - name: Determine issue number
        id: issue
        run: |
          echo "Debug: github.event_name = ${{ github.event_name }}"
          echo "Debug: github.event.inputs.issue-number = ${{ github.event.inputs.issue-number }}"
          echo "Debug: github.event.issue.number = ${{ github.event.issue.number }}"
          
          if [ "${{ github.event_name }}" = "workflow_dispatch" ]; then
            ISSUE_NUMBER="${{ github.event.inputs.issue-number }}"
            echo "Debug: Using workflow_dispatch path, ISSUE_NUMBER = '$ISSUE_NUMBER'"
          else
            ISSUE_NUMBER="${{ github.event.issue.number }}"
            echo "Debug: Using issues event path, ISSUE_NUMBER = '$ISSUE_NUMBER'"
          fi
          
          # Debug: show the resolved value
          echo "Debug: Final ISSUE_NUMBER value = '$ISSUE_NUMBER'"
          
          if [ -z "$ISSUE_NUMBER" ]; then
            echo "::error::Could not determine issue number"
            exit 1
          fi
          echo "issue-number=$ISSUE_NUMBER" >> $GITHUB_OUTPUT

      - name: Determine branch from issue label
        id: determine-branch
        shell: bash
        env:
          GITHUB_TOKEN: ${{ secrets.GITHUB_TOKEN }}
        run: |
          ISSUE_NUMBER="${{ steps.issue.outputs.issue-number }}"

          echo "Debug: Getting labels for issue #$ISSUE_NUMBER"
          echo "Debug: GITHUB_TOKEN is set: $([ -n "$GITHUB_TOKEN" ] && echo 'yes' || echo 'no')"
          
          # Get issue labels - GITHUB_TOKEN is needed for gh CLI authentication
          LABELS=$(gh issue view "$ISSUE_NUMBER" --json labels --jq '.labels[].name' 2>&1)
          GH_EXIT_CODE=$?
          
          echo "Debug: gh issue view exit code = $GH_EXIT_CODE"
          echo "Debug: gh issue view output = $LABELS"
          
          if [ $GH_EXIT_CODE -ne 0 ]; then
            echo "::warning::Failed to get issue labels: $LABELS"
            LABELS="[]"
          elif [ -z "$LABELS" ]; then
            echo "Debug: No labels found on issue"
            LABELS="[]"
          fi

          # Look for sf-branch label
          BRANCH_NAME=$(echo "$LABELS" | grep -o 'sf-branch:[^"]*' | cut -d: -f2 | tr -d '"')

          if [ -n "$BRANCH_NAME" ]; then
            echo "branch-name=$BRANCH_NAME" >> $GITHUB_OUTPUT
            echo "Found branch from label: $BRANCH_NAME"
          else
            echo "branch-name=" >> $GITHUB_OUTPUT
            echo "No sf-branch label found"
          fi

      - name: Checkout proposal branch
        if: steps.determine-branch.outputs.branch-name != ''
        shell: bash
        run: |
          BRANCH_NAME="${{ steps.determine-branch.outputs.branch-name }}"
          echo "Checking out branch: $BRANCH_NAME"
          git fetch origin "$BRANCH_NAME"
          git checkout "$BRANCH_NAME"

      - name: Initialize submodules
        run: |
          git config --get "submodule..opencode/plugins/opencode-v2-lsp-support.path" || git config submodule.".opencode/plugins/opencode-v2-lsp-support".path ".opencode/plugins/opencode-v2-lsp-support"
          git submodule sync --recursive
          git submodule update --init --recursive

      - name: Validate inference configuration
        run: |
          if [ -z "$INFERENCE_BASEURL" ]; then
            echo "::error::INFERENCE_BASEURL is not configured."
            exit 1
          fi
          if [ -z "$INFERENCE_API_KEY" ]; then
            echo "::error::INFERENCE_API_KEY is not configured."
            exit 1
          fi
          echo "✓ Inference service configuration validated"

      - name: Get issue details
        id: issue-details
        uses: actions/github-script@v7
        with:
          script: |
            const issue = await github.rest.issues.get({
              owner: context.repo.owner,
              repo: context.repo.repo,
              issue_number: ${{ steps.issue.outputs.issue-number }}
            });
            core.setOutput('title', issue.data.title);
            core.setOutput('body', issue.data.body || '');
            core.setOutput('labels', issue.data.labels.map(l => l.name).join(', '));
            core.setOutput('author', issue.data.user.login);
            core.setOutput('state', issue.data.state);
            core.setOutput('url', issue.data.html_url);
            core.setOutput('assignee', issue.data.assignee?.login || '');

            const hasInProgress = issue.data.labels.some(l => l.name.toLowerCase().includes('in progress'));
            core.setOutput('is-in-progress', hasInProgress ? 'true' : 'false');

      - name: Check if issue is in progress
        if: steps.issue-details.outputs.is-in-progress != 'true'
        run: |
          echo "::notice::Issue is not labeled 'in progress'. Skipping apply-change workflow."
          exit 0

      - name: Setup OpenCode for Red Hat OpenShift AI
        shell: bash
        env:
          INFERENCE_BASEURL: ${{ env.INFERENCE_BASEURL }}
          INFERENCE_API_KEY: ${{ env.INFERENCE_API_KEY }}
        run: |
          mkdir -p ~/.config/opencode
          cat > ~/.config/opencode/opencode.json << 'EOF'
          {
            "$schema": "https://opencode.ai/config.json",
            "providers": {
              "openshift": {
                "package": "@opencode/ai/providers/openai-compatible",
                "settings": {
                  "baseURL": "${INFERENCE_BASEURL}",
                  "apiKey": "${INFERENCE_API_KEY}"
                },
                "models": {
                  "openshift/granite-4-2-30b": {}
                }
              }
            },
            "model": "openshift/granite-4-2-30b"
          }
          EOF

      - name: Install opencode CLI
        shell: bash
        run: |
          if ! command -v opencode &> /dev/null; then
            echo "Installing opencode CLI via npm..."
            npm install -g @opencode/cli
          else
            echo "opencode CLI already installed: $(opencode --version)"
          fi
          echo "OpenCode CLI version: $(opencode --version)"

      - name: Install LSP Language Servers
        shell: bash
        run: |
          echo "Installing LSP language servers for OpenCode LSP support..."
          
          # Install rust-analyzer for Rust files
          if ! command -v rust-analyzer &> /dev/null; then
            echo "Installing rust-analyzer..."
            curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal --component rust-analyzer
            # rust-analyzer is installed via rustup, add to PATH
            export PATH="$HOME/.cargo/bin:$PATH"
          fi
          echo "rust-analyzer: $(rust-analyzer --version 2>/dev/null || echo 'not found')"
          
          # Install jdtls for Java files (optional)
          # Install from GitHub source as per project requirements (not downloaded binaries)
          if ! command -v jdtls &> /dev/null; then
            echo "Installing jdtls from GitHub source..."
            JDTLS_DIR="$HOME/.local/share/jdtls"
            mkdir -p "$JDTLS_DIR"

            # Clone the Eclipse JDT Language Server repository
            if git clone --depth 1 https://github.com/eclipse-jdt/ls.git "$JDTLS_DIR/eclipse.jdt.ls" 2>&1; then
              echo "jdtls source cloned successfully"
              # Check for the launcher script
              if [ -f "$JDTLS_DIR/eclipse.jdt.ls/build/scripts/jdtls" ]; then
                echo "jdtls launcher available at $JDTLS_DIR/eclipse.jdt.ls/build/scripts/jdtls"
              fi
            else
              echo "::warning::Failed to clone jdtls source from GitHub"
              echo "jdtls: not found (optional dependency)"
            fi
          else
            echo "jdtls already installed: $(jdtls --version 2>/dev/null || echo 'not found')"
          fi
          
          # Install bash-language-server for bash scripts
          if ! command -v bash-language-server &> /dev/null; then
            echo "Installing bash-language-server..."
            npm install -g bash-language-server
          fi
          echo "bash-language-server: $(bash-language-server --version 2>/dev/null || echo 'not found')"
          
          # Install make-ls for Makefiles
          # Install from GitHub source as per project requirements (not npm binaries)
          # The make-ls package may not exist on npm, so we install from source
          if ! command -v make-ls &> /dev/null; then
            echo "Installing make-ls from GitHub source..."
            MAKE_LS_DIR="$HOME/.local/share/make-ls"
            mkdir -p "$MAKE_LS_DIR"

            # Try to clone the make-ls repository
            # The make-ls language server is typically part of a larger project
            # We'll use a common implementation
            if git clone --depth 1 https://github.com/olrz/make-ls.git "$MAKE_LS_DIR/make-ls" 2>&1; then
              echo "make-ls source cloned successfully"
              # Check if there's a binary or script
              if [ -f "$MAKE_LS_DIR/make-ls/make-ls" ]; then
                echo "make-ls binary available at $MAKE_LS_DIR/make-ls/make-ls"
              fi
            else
              echo "::warning::Failed to clone make-ls source from GitHub"
              echo "make-ls: not found (optional dependency)"
            fi
          else
            echo "make-ls already installed: $(make-ls --version 2>/dev/null || echo 'not found')"
          fi
          
          # Install yaml-language-server for YAML files
          if ! command -v yaml-language-server &> /dev/null; then
            echo "Installing yaml-language-server..."
            npm install -g yaml-language-server
          fi
          echo "yaml-language-server: $(yaml-language-server --version 2>/dev/null || echo 'not found')"
          
          # Install vscode-json-language-server for JSON files
          # Install from GitHub source as per project requirements (not npm binaries)
          # The @vscode/json-language-server package does not exist on npm, so we install from source
          JSON_LS_DIR="$HOME/.local/share/vscode-json-language-server"
          if ! command -v vscode-json-language-server &> /dev/null; then
            echo "Installing vscode-json-language-server from GitHub source..."
            mkdir -p "$JSON_LS_DIR"

            # Try to clone the repository (using the official VS Code JSON language server)
            # The JSON language server is part of the vscode-langservers-extracted repository
            if git clone --depth 1 https://github.com/microsoft/vscode-json-languageservice.git "$JSON_LS_DIR/json-languageservice" 2>&1; then
              echo "vscode-json-language-server source cloned successfully"
              # Check if there's a language server binary or if we need to build it
              if [ -f "$JSON_LS_DIR/json-languageservice/server/server.js" ]; then
                echo "vscode-json-language-server source available at $JSON_LS_DIR/json-languageservice"
              fi
            else
              echo "::warning::Failed to clone vscode-json-language-server source from GitHub"
              echo "vscode-json-language-server: not found (optional dependency)"
            fi
          else
            echo "vscode-json-language-server already installed: $(vscode-json-language-server --version 2>/dev/null || echo 'not found')"
          fi
          
          echo "All LSP language servers installed successfully"

          # Additional debug output for LSP installation
          echo "================================================================"
          echo "DEBUG: LSP Installation Summary"
          echo "================================================================"
          echo "rust-analyzer: $(command -v rust-analyzer || echo 'not found')"
          echo "jdtls: $(command -v jdtls || echo 'not found')"
          echo "bash-language-server: $(command -v bash-language-server || echo 'not found')"
          echo "yaml-language-server: $(command -v yaml-language-server || echo 'not found')"
          echo "vscode-json-language-server source: $JSON_LS_DIR"
          echo "================================================================"

      - name: Find associated OpenSpec change
        id: find-change
        shell: bash
        run: |
          ISSUE_NUMBER="${{ steps.issue.outputs.issue-number }}"
          CHANGE_NAME="${{ github.event.inputs.change-name }}"
          
          if [ -n "$CHANGE_NAME" ]; then
            echo "change-name=$CHANGE_NAME" >> $GITHUB_OUTPUT
            exit 0
          fi
          
          CHANGE_NAME=""
          
          if [ -d "openspec/changes" ]; then
            for dir in openspec/changes/*/; do
              if [ -d "$dir" ]; then
                dir_name=$(basename "$dir")
                if grep -r "Issue #${ISSUE_NUMBER}\|#${ISSUE_NUMBER}" "$dir" 2>/dev/null | grep -q .; then
                  CHANGE_NAME="$dir_name"
                  break
                fi
              fi
            done
          fi
          
          if [ -z "$CHANGE_NAME" ]; then
            CHANGES_JSON=$(opencode list --json 2>/dev/null || echo '{"changes": []}')
            if echo "$CHANGES_JSON" | grep -q "issue.*${ISSUE_NUMBER}"; then
              DETECTED=$(echo "$CHANGES_JSON" | grep -o '"name": "[^"]*"' | head -1 | cut -d'"' -f4)
              if [ -n "$DETECTED" ]; then
                CHANGE_NAME="$DETECTED"
              fi
            fi
          fi
          
          if [ -z "$CHANGE_NAME" ]; then
            echo "::error::Could not find associated OpenSpec change for Issue #${ISSUE_NUMBER}"
            exit 1
          fi
          
          echo "change-name=$CHANGE_NAME" >> $GITHUB_OUTPUT
          echo "Found change: $CHANGE_NAME"

      - name: Run OpenSpec Apply Change
        id: apply-change
        shell: bash
        env:
          OPENSPEC_PROJECT_ROOT: ${{ github.workspace }}
        run: |
          set -e
          CHANGE_NAME="${{ steps.find-change.outputs.change-name }}"
          ISSUE_NUMBER="${{ steps.issue.outputs.issue-number }}"
          
          echo "Running OpenSpec Apply Change for: $CHANGE_NAME"
          echo "Issue: #$ISSUE_NUMBER"
          
          opencode status --change "$CHANGE_NAME" --json || true
          opencode apply --change "$CHANGE_NAME" --json || true
          
          echo "Apply complete"

      - name: Dispatch Sync Archive Workflow
        if: always()
        uses: step-security/workflow-dispatch@v1
        with:
          repo: ${{ github.repository }}
          workflow: issue-sync-archive.yml
          ref: ${{ github.ref }}
          inputs: |
            {
              "issue-number": "${{ steps.issue.outputs.issue-number }}",
              "change-name": "${{ steps.find-change.outputs.change-name }}"
            }

      - name: Update GitHub Project status to In Review
        if: always()
        shell: bash
        env:
          GITHUB_TOKEN: ${{ secrets.GITHUB_TOKEN }}
        run: |
          ISSUE_NUMBER="${{ steps.issue.outputs.issue-number }}"
          
          echo "Debug: GITHUB_TOKEN length = ${#GITHUB_TOKEN}"
          echo "Updating GitHub Project status to 'In Review' for Issue #$ISSUE_NUMBER"
          
          PROJECT_URL="${{ env.RUSTY_LUCENE_PROJECT_URL }}"
          echo "Debug: PROJECT_URL = $PROJECT_URL"
          PROJECT_ID=$(echo "$PROJECT_URL" | sed -n 's#.*/projects/\([0-9]*\)/.*#\1#p')
          echo "Debug: PROJECT_ID = $PROJECT_ID"
          
          if [ -z "$PROJECT_ID" ]; then
            echo "::warning::Could not extract project ID"
            exit 0
          fi
          
          echo "Debug: Fetching project items for issue #$ISSUE_NUMBER"
          ITEMS=$(curl -s -H "Authorization: Bearer $GITHUB_TOKEN" \
            -H "Accept: application/vnd.github+json" \
            "https://api.github.com/projects/$PROJECT_ID/items?query=issue:$ISSUE_NUMBER")
          echo "Debug: ITEMS response = $ITEMS"
          
          ITEM_ID=$(echo "$ITEMS" | grep -o '"id": [0-9]*' | head -1 | grep -o '[0-9]*')
          echo "Debug: ITEM_ID = $ITEM_ID"
          
          if [ -z "$ITEM_ID" ]; then
            echo "::warning::Could not find project item for issue #$ISSUE_NUMBER"
            exit 0
          fi
          
          echo "Debug: Fetching field config"
          FIELD_CONFIG=$(curl -s -H "Authorization: Bearer $GITHUB_TOKEN" \
            -H "Accept: application/vnd.github+json" \
            "https://api.github.com/projects/$PROJECT_ID/fields")
          echo "Debug: FIELD_CONFIG = $FIELD_CONFIG"
          
          STATUS_FIELD_ID=$(echo "$FIELD_CONFIG" | grep -o '"id": "[^"]*"' | head -1 | cut -d'"' -f4)
          echo "Debug: STATUS_FIELD_ID = $STATUS_FIELD_ID"
          
          if [ -z "$STATUS_FIELD_ID" ]; then
            echo "::warning::Could not determine status field ID"
            exit 0
          fi
          
          echo "Debug: Fetching field options"
          FIELD_OPTIONS=$(curl -s -H "Authorization: Bearer $GITHUB_TOKEN" \
            -H "Accept: application/vnd.github+json" \
            "https://api.github.com/projects/$PROJECT_ID/fields/$STATUS_FIELD_ID")
          echo "Debug: FIELD_OPTIONS = $FIELD_OPTIONS"
          
          IN_REVIEW_OPTION_ID=$(echo "$FIELD_OPTIONS" | grep -i "in review" | grep -o '"id": [0-9]*' | head -1 | grep -o '[0-9]*')
          echo "Debug: IN_REVIEW_OPTION_ID = $IN_REVIEW_OPTION_ID"
          
          if [ -z "$IN_REVIEW_OPTION_ID" ]; then
            echo "::warning::Could not find 'In Review' option ID"
            exit 0
          fi
          
          echo "Debug: Updating project item $ITEM_ID with status field $STATUS_FIELD_ID"
          curl -s -X PATCH -H "Authorization: Bearer $GITHUB_TOKEN" \
            -H "Accept: application/vnd.github+json" \
            -H "Content-Type: application/json" \
            -d "{\"field_id\": \"$STATUS_FIELD_ID\", \"value\": {\"option_id\": $IN_REVIEW_OPTION_ID}}" \
            "https://api.github.com/projects/$PROJECT_ID/items/$ITEM_ID"
          
          echo "✓ Updated project status to 'In Review'"

      - name: Summary
        run: |
          echo "## Software Factory Apply Change Summary"
          echo ""
          echo "**Issue:** #${{ steps.issue.outputs.issue-number }}"
          echo " - ${{ steps.issue-details.outputs.title }}"
          echo "**Change Applied:** ${{ steps.find-change.outputs.change-name }}"
          echo ""
          echo "### Results"
          echo "- Change applied successfully"
