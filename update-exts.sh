#!/bin/bash
set -e

skip=()
semver=(Citizen MultiPurge SemanticMediaWiki SemanticResultFormats SemanticScribunto TabberNeue)

source .env
cd "$(dirname "$0")"
git submodule init

for i in html/{extensions,skins}/*; do
	echo -n "$i -> "
	if [[ ! -e $i/.git ]]; then
		echo "Not a git repo?"
		continue
	fi

	if [[ " ${skip[@]} " =~ " $(basename $i) " ]]; then
		echo "Skipped"
		continue
	fi

	cd $i
	rev=$(git rev-parse --abbrev-ref HEAD)
	if [[ $rev == HEAD || " ${semver[@]} " =~ " $(basename $i) " ]]; then
		git fetch -qf --tags origin
		current=$(git describe --tags --abbrev=0)
		major=${current#v}
		major=${major%%.*}

		tag=$(git tag --sort=-v:refname | grep -E "^v?$major\.[0-9]+(\.[0-9]+)*$" | head -1 || :)
		if [[ -z $tag || $(printf "%s\n" "${current#v}" "${tag#v}" | sort -V | tail -1) != "${tag#v}" ]]; then
			echo "$current"
		else
			echo "$current -> $tag"
			git checkout -q $tag
		fi
	else
		if [[ $rev =~ REL* ]]; then
			rev=$MW_GIT_REF
		fi
		echo $rev
		git pull --ff-only origin $rev || :
	fi

	git submodule update --init --recursive || :
	cd ../../..
done

docker compose exec mediawiki \
	composer update --no-dev --optimize-autoloader

for i in $WIKIS; do
	docker compose exec mediawiki \
		maintenance/run --wiki $i update --quick --skip-config-validation
done

docker compose restart mediawiki jobrunner
rm -rf cache/*
