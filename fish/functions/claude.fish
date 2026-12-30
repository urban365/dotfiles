# Use my own Claude login: conf.d/anthropic.fish points these at the work LLM proxy.
# `command claude` still goes through the proxy.
function claude --wraps claude
    env -u ANTHROPIC_BASE_URL -u ANTHROPIC_API_KEY claude $argv
end
