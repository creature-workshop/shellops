# lib/releases/reach.sh (module)

On release, a deployment site is reached. Given a site and a version, this
finds the tag that records the version and asks the promotion ladder which
targets a tag at that rung points to at the site. Then the site is reached
with the tag's commit the way its kind says (lib/sites/api.sh), with those
targets following; a site of no kind has its targets reached as the ladder
wrote them (ADRs 000020, 000026 and 000027). A promotion reaches every site
the rung points at. So the tag, and the branches that follow it, land
wherever the rung reaches and nowhere else.

## Public functions

### `releases__release_promote`

Reaches every deployment site a tag at <version>'s rung points at, in the
ladder's order. A refused site stops the ones after it. Non-zero when the
ladder does not climb the rung, or a site is refused (releases__release_reach says
how).

Usage: releases__release_promote <version>

### `releases__release_reach`

Reaches the deployment site <site> for <version>. The tag that records the
version names the rung, and the ladder says which targets that rung points
to at the site. A site with a kind is reached the way that kind says, the
targets following; a site with none has its targets reached as the ladder
wrote them. Non-zero when no tag records the version, the ladder does not
climb its rung, or the site or a target is refused.

Usage: releases__release_reach <site> <version>

## Private functions

- `__releases__reach__site_refused`

