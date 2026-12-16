#!/usr/bin/env bash
# Makes or replaces the deploy key of one site. Run it on your own machine (on Windows in Git Bash), signed in
# with gh; not on the server:
#
#   bash new-deploy-key.sh koken
#
# It makes a key pair, puts the private key, the host and the host key in the site's GitHub environment, which
# must exist already, and prints the command that lets the server accept the key. The private key exists nowhere
# else: the files are gone when the script ends. Until that command has run on the server, the site cannot deploy.

set -euo pipefail

HOST=37.97.229.165
# The server's host key, from /etc/ssh/ssh_host_ed25519_key.pub: another server is refused.
FINGERPRINT=SHA256:U2iklDQJd4lLVa5BtQpqExV1J1wiSnP3a+/j/DBR0mo
WEBSITES=Garanas/jipwijnia-websites

site="${1:-}"
case "$site" in
    vault)  repo=Garanas/faf-workshop environment=production script=vault-deploy ;;
    dansen) repo=$WEBSITES environment=dansen script=dance-deploy ;;
    koken)  repo=$WEBSITES environment=koken script=koken-deploy ;;
    home)   repo=$WEBSITES environment=home script=cv-deploy ;;
    *)
        echo "Usage: bash $0 vault|dansen|koken|home    (home is the cv)" >&2
        exit 1
        ;;
esac

# First, so nothing has changed yet when this is wrong.
if ! gh api "repos/$repo/environments/$environment" >/dev/null; then
    echo "No environment $environment in $repo, or gh is not signed in (gh auth login)." >&2
    exit 1
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"

ssh-keyscan -t ed25519 "$HOST" > known-hosts 2>/dev/null || true
if ! ssh-keygen -lf known-hosts | grep -F "$FINGERPRINT" >/dev/null; then
    echo "The host key of $HOST is not $FINGERPRINT: stopped, nothing changed." >&2
    exit 1
fi

ssh-keygen -q -t ed25519 -N "" -C "github-deploy-$site" -f key
gh secret set DEPLOY_KNOWN_HOSTS --repo "$repo" --env "$environment" < known-hosts
gh secret set DEPLOY_HOST --repo "$repo" --env "$environment" --body "$HOST"
gh secret set DEPLOY_SSH_KEY --repo "$repo" --env "$environment" < key

cat <<END

Now on the server. This replaces the site's old key, if it had one:

sudo sed -i '\\#"/usr/local/bin/$script"#d' /home/deploy/.ssh/authorized_keys
echo 'command="/usr/local/bin/$script",restrict $(cat key.pub)' | sudo tee -a /home/deploy/.ssh/authorized_keys

Then run the site's deploy again on GitHub to see that it works.
END
