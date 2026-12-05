$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'shared-camofox-image.ps1')

$script:A = 'sha256:' + ('a' * 64)
$script:B = 'sha256:' + ('b' * 64)
$script:Latest = $script:A
$script:Consumers = @{}
$script:Aliases = @{}
$script:ConfiguredRefs = @()
$script:TagCalls = 0

# Only this isolated test uses a mock Docker; the host and Docker daemon are not touched.
function docker {
    $global:LASTEXITCODE = 0
    $Ref = [string]$args[-1]
    switch ("$($args[0]) $($args[1])") {
        'ps -a' {
            if ($Ref -ceq '{{.Names}}') { return @($script:Consumers.Keys) }
            if ($Ref -ceq '{{.Image}}') { return $script:ConfiguredRefs }
        }
        'image ls' {
            if ($Ref -ceq 'influencerresearch-camofox:latest') { return $script:Latest }
            if ($script:Aliases.ContainsKey($Ref)) { return $script:Aliases[$Ref] }
            return
        }
        'container inspect' { return $script:Consumers[$Ref] }
        'image inspect' {
            if ($Ref -ceq 'influencerresearch-camofox:latest') { return $script:Latest }
            if ($script:Aliases.ContainsKey($Ref)) { return $script:Aliases[$Ref] }
            $global:LASTEXITCODE = 1
            return
        }
        'image tag' {
            $script:Aliases[$Ref] = [string]$args[2]
            $script:TagCalls++
            return
        }
        'image rm' {
            if ($args[2] -cne '--no-prune') { throw 'Unexpected removal flags.' }
            $script:Aliases.Remove($Ref)
            return
        }
    }
    throw "Unexpected Docker mock invocation."
}

function Assert-True([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

Assert-True ($null -eq (Protect-SharedCamofoxImage)) 'Standalone IR must not pin anything.'
$script:Consumers['firecrawl-camofox-research-1'] = $script:B
Assert-True ($null -eq (Protect-SharedCamofoxImage)) 'Do not pin an image Firecrawl never consumed.'
$script:Consumers['firecrawl-camofox-research-1'] = $script:A
$script:Consumers['firecrawl-camofox-research-proxy-1'] = $script:A
$Pin = Protect-SharedCamofoxImage
Assert-True ($script:Aliases[$Pin.Tag] -ceq $script:A) 'Both consumers need the exact old image.'
Assert-True ($null -eq (Protect-SharedCamofoxImage)) 'Existing exact alias must not be duplicated.'
$script:ConfiguredRefs = @($Pin.Tag)
Remove-RedundantSharedCamofoxPin $Pin
Assert-True ($script:Aliases.Count -eq 1) 'Do not remove an explicitly referenced alias.'
$script:ConfiguredRefs = @()
Remove-RedundantSharedCamofoxPin $Pin
Assert-True ($script:Aliases.Count -eq 0) 'No-op build must not leave a redundant alias.'

$Pin = Protect-SharedCamofoxImage
$script:Latest = $script:B
Remove-RedundantSharedCamofoxPin $Pin
Assert-True ($script:Aliases[$Pin.Tag] -ceq $script:A) 'Retain the image still consumed by Firecrawl.'
Assert-True ($null -eq (Protect-SharedCamofoxImage)) 'A further IR build must not accumulate unused intermediate aliases.'
Assert-True ($script:TagCalls -eq 2) 'Unexpected alias creation.'
Write-Output 'SHARED_CAMOFOX_IMAGE_TEST_OK'
