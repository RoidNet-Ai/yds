# Paused workflows

## ios-screenshots.yml

**Status: paused.** The file is `ios-screenshots.yml.disabled`; nothing can dispatch it.

**Why:** the iOS simulator screenshot workflow spends macOS runner minutes and, while the
capture pipeline is still being built, most of its runs produce nothing. The pipeline is
being worked in three repos only (dgsprep, ekpssprep, nooraniqaida.learnquran); they keep
the workflow live. This repo is not part of that work right now.

**To resume:** rename `ios-screenshots.yml.disabled` back to `ios-screenshots.yml`.

**Read this before editing any workflow file:** pushing a change to a workflow file
re-enables that workflow. If you touch `ios-screenshots.yml` here, even to edit a comment,
it comes back on and will start queueing macOS runs again. Pause it again in the same
commit if that is not what you meant.
