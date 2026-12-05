# Preserve only a currently consumed shared image while Compose moves the IR tag.
# Firecrawl's existing reviewed refresh releases the same transaction alias
# after both consumers are healthy. This is not a permanent rollback archive.
function Protect-SharedCamofoxImage {
    $Names = @(& docker ps -a --filter 'label=com.docker.compose.project=firecrawl' --format '{{.Names}}')
    if ($LASTEXITCODE -ne 0) { throw 'Cannot enumerate shared Camofox consumers.' }
    $Consumers = @($Names | Where-Object { $_ -cin @('firecrawl-camofox-research-1', 'firecrawl-camofox-research-proxy-1') })
    if ($Consumers.Count -eq 0) { return }

    $Ids = @(& docker image ls --no-trunc --format '{{.ID}}' 'influencerresearch-camofox:latest')
    if ($LASTEXITCODE -ne 0 -or $Ids.Count -gt 1) { throw 'Cannot resolve the current shared Camofox tag.' }
    if ($Ids.Count -eq 0) { return }
    $Current = [string]$Ids[0]
    if ($Current -cnotmatch '^sha256:[a-f0-9]{64}$') { throw 'Unexpected shared image identity.' }
    $Used = $false
    foreach ($Consumer in $Consumers) {
        $ImageId = [string](& docker container inspect --format '{{.Image}}' $Consumer)
        if ($LASTEXITCODE -ne 0 -or $ImageId -cnotmatch '^sha256:[a-f0-9]{64}$') { throw 'Cannot verify shared consumer image.' }
        if ($ImageId -ceq $Current) { $Used = $true }
    }
    # Repeated IR builds while Firecrawl lags must not accumulate aliases for
    # intermediate images that Firecrawl never consumed.
    if (-not $Used) { return }
    $Tag = "influencerresearch-camofox:rollback-$($Current.Substring(7,12))"
    $Existing = @(& docker image ls --no-trunc --format '{{.ID}}' $Tag)
    if ($LASTEXITCODE -ne 0 -or $Existing.Count -gt 1) { throw 'Cannot check shared image alias.' }
    if ($Existing.Count -eq 1) {
        if ([string]$Existing[0] -cne $Current) { throw 'Shared image alias collision.' }
        return
    }
    & docker image tag $Current $Tag | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Cannot retain the image still used by Firecrawl.' }
    $Actual = [string](& docker image inspect --format '{{.Id}}' $Tag)
    if ($LASTEXITCODE -ne 0 -or $Actual -cne $Current) { throw 'Shared image alias verification failed.' }
    return [pscustomobject]@{ Tag = $Tag; ImageId = $Current }
}

function Remove-RedundantSharedCamofoxPin {
    param($Pin)
    if ($null -eq $Pin) { return }
    $PreviousExit = $global:LASTEXITCODE
    $PSNativeCommandUseErrorActionPreference = $false
    try {
        # Only remove a newly created alias when the build did not move latest.
        # When latest moves, Firecrawl still owns the old image until its scoped
        # readiness checks pass, and its refresh releases the alias.
        $Current = [string](& docker image inspect --format '{{.Id}}' 'influencerresearch-camofox:latest' 2>$null)
        if ($LASTEXITCODE -ne 0 -or $Current -cne $Pin.ImageId) { return }
        $Actual = [string](& docker image inspect --format '{{.Id}}' $Pin.Tag 2>$null)
        if ($LASTEXITCODE -ne 0 -or $Actual -cne $Pin.ImageId) { return }
        $Refs = @(& docker ps -a --format '{{.Image}}' 2>$null)
        if ($LASTEXITCODE -ne 0 -or @($Refs | Where-Object { $_ -cin @($Pin.Tag, "docker.io/library/$($Pin.Tag)", "library/$($Pin.Tag)") }).Count) { return }
        & docker image rm --no-prune $Pin.Tag 2>$null | Out-Null
        if ($LASTEXITCODE -ne 0) { Write-Warning 'Shared image alias retained for local review.' }
    } catch {
        Write-Warning 'Shared image alias cleanup could not be verified.'
    } finally {
        $global:LASTEXITCODE = $PreviousExit
    }
}
