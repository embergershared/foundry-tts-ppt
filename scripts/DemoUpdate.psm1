#Requires -Version 7.0
<#
.SYNOPSIS
    Keeps the demo on an up-to-date main (issue #35), for scripts/Start-Demo.ps1.

.DESCRIPTION
    The launcher runs whatever the clone has checked out, so a clone left on a work branch, or
    behind GitHub, ran stale code. Before the demo starts:
      Get-MainCheckout     the main clone's folder, even when the launcher was started from a
                           linked worktree (its first `git worktree list` entry).
      Update-CloneToMain   fetches origin, switches to main, fast-forwards it to origin/main.
    It never loses work: it stops (throws) with uncommitted changes to tracked files on another
    branch, or when main can't be fast-forwarded. The exception is the files it is told to carry
    (CarryFiles: foundry-tts.toml, where the tuning window saves profiles, issue #49): when they
    are the only uncommitted changes, git switches to main with them, or refuses (main's copy
    differs) and it stops. Without a network it warns and keeps the local main.
    tests/scripts/Test-DemoUpdate.ps1 tests it on scratch repositories.
#>

Set-StrictMode -Version Latest

function Invoke-Git {
    <# Runs git in a folder; returns its output lines, or throws with them when it fails. #>
    param([Parameter(Mandatory)] [string] $Root, [Parameter(Mandatory)] [string[]] $Arguments, [switch] $AllowFailure)
    $output = @(& git -C $Root @Arguments 2>&1 | ForEach-Object { "$_" })
    if ($LASTEXITCODE -ne 0 -and -not $AllowFailure) {
        throw "git $($Arguments -join ' ') failed in ${Root}:`n$($output -join "`n")"
    }
    , $output
}

function Get-MainCheckout {
    <# The main clone's folder: the first working tree git lists, whichever worktree Root is. #>
    param([Parameter(Mandatory)] [string] $Root)
    $lines = Invoke-Git -Root $Root -Arguments @('worktree', 'list', '--porcelain')
    $first = if ($lines.Count) { $lines[0] } else { '' }
    if ($first -notmatch '^worktree (.+)$') { throw "git worktree list gave no folder for ${Root}: '$first'" }
    [System.IO.Path]::GetFullPath($Matches[1])
}

function Update-CloneToMain {
    <# Brings the clone at Root to an up-to-date Branch (main). CarryFiles (paths from the clone's
       root) may have uncommitted changes on another branch: they go along to Branch. Returns what
       it did: Before / After (branch and commit), Changed (anything moved), Fetched, Carried (the
       files whose changes went along), Summary. #>
    param(
        [Parameter(Mandatory)] [string] $Root,
        [string] $Branch = 'main',
        [string] $Remote = 'origin',
        [string[]] $CarryFiles = @()
    )
    $headBefore = (Invoke-Git -Root $Root -Arguments @('rev-parse', 'HEAD')) -join ''
    $current = (Invoke-Git -Root $Root -Arguments @('branch', '--show-current')) -join ''
    $before = if ($current) { $current } else { "detached at $($headBefore.Substring(0, 7))" }

    Invoke-Git -Root $Root -Arguments @('fetch', '-q', '--prune', $Remote) -AllowFailure | Out-Null
    $fetched = $LASTEXITCODE -eq 0
    if (-not $fetched) {
        Write-Warning "Could not reach $Remote (no network?): the demo runs the local $Branch, which may be behind GitHub."
    }

    $carried = @()
    if ($current -ne $Branch) {
        # Tracked files changed against HEAD, staged or not; a rename lists both of its paths.
        $lines = Invoke-Git -Root $Root -Arguments @('diff', '--name-only', '--no-renames', 'HEAD')
        $changes = @($lines | Where-Object { $_ })
        $blocking = @($changes | Where-Object { $_ -notin $CarryFiles })
        if ($blocking) {
            throw ("The clone at $Root is on '$before' with uncommitted changes ($($changes.Count) file(s): " +
                "$($changes -join ', ')), so it can't switch to $Branch without risking them. Commit or stash " +
                "them (git stash), then start the demo again; or start it with -NoUpdate to run '$before' as it is.")
        }
        # git switch keeps uncommitted changes, and refuses when the branch's copy of a changed file differs.
        $switch = Invoke-Git -Root $Root -Arguments @('switch', '-q', $Branch) -AllowFailure
        if ($LASTEXITCODE -ne 0) {
            throw ("The clone at $Root is on '$before' with uncommitted changes to $($changes -join ', '), and " +
                "$Branch's copy differs, so git can't take them along to ${Branch}:`n$($switch -join "`n")`n" +
                "Commit them on '$before', or stash them (git stash), then start the demo again; or start it " +
                "with -NoUpdate to run '$before' as it is.")
        }
        $carried = $changes
    }

    if ($fetched) {
        $ahead = [int] ((Invoke-Git -Root $Root -Arguments @('rev-list', '--count', "$Remote/$Branch..$Branch")) -join '')
        if ($ahead -gt 0) {
            throw ("$Branch at $Root has $ahead commit(s) that aren't on GitHub ($Remote/$Branch), so it can't be " +
                "fast-forwarded. Changes reach $Branch only through a PR: move them to a branch, then reset " +
                "$Branch to $Remote/$Branch; or start the demo with -NoUpdate.")
        }
        $merge = Invoke-Git -Root $Root -Arguments @('merge', '-q', '--ff-only', "$Remote/$Branch") -AllowFailure
        if ($LASTEXITCODE -ne 0) {
            throw ("$Branch at $Root couldn't be fast-forwarded to $Remote/${Branch}:`n$($merge -join "`n")`n" +
                "Usually local changes to files the update touches: commit or stash them, or start with -NoUpdate.")
        }
    }

    $headAfter = (Invoke-Git -Root $Root -Arguments @('rev-parse', 'HEAD')) -join ''
    $subject = (Invoke-Git -Root $Root -Arguments @('log', '-1', '--format=%h %s')) -join ''
    $changed = ($current -ne $Branch) -or ($headAfter -ne $headBefore)
    $summary = if (-not $changed) { "On $Branch, up to date: $subject" }
    elseif ($current -ne $Branch) { "Switched from '$before' to $Branch, now at: $subject" }
    else { "Updated $Branch from $($headBefore.Substring(0, 7)) to: $subject" }
    if ($carried) { $summary += " (kept the uncommitted changes to $($carried -join ', '))" }
    [pscustomobject]@{
        Before  = $before
        After   = $Branch
        Changed = $changed
        Fetched = $fetched
        Carried = $carried
        Summary = $summary
    }
}

Export-ModuleMember -Function Get-MainCheckout, Update-CloneToMain
