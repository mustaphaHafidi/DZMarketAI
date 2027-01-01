"""Soumet un build deja envoye a App Store Connect a la revue Apple.

Lance par le workflow Codemagic `ios-app-store-review` (les identifiants Apple
viennent de l'integration Codemagic, rien n'est stocke dans le depot).
Variables : APP_BUILD_NAME, APP_BUILD_NUMBER.
"""

import json
import os
import subprocess
import sys
import tempfile

BUNDLE_ID = "com.dzmarket.app"

WHATS_NEW = {
    "fr": (
        "Annonces : le numéro du vendeur s'affiche quand il l'a indiqué.\n"
        "Discussions : « Contacter » ouvre une discussion vide, rien n'est "
        "envoyé avant votre premier message.\n"
        "Corrections et améliorations de stabilité."
    ),
    "ar": (
        "الإعلانات: يظهر رقم هاتف البائع إذا أضافه.\n"
        "المحادثات: زر التواصل يفتح محادثة فارغة، ولا يُرسل أي شيء قبل "
        "رسالتك الأولى.\n"
        "إصلاحات وتحسينات في الاستقرار."
    ),
    "en": (
        "Listings: the seller's phone number is shown when provided.\n"
        "Chat: Contact opens an empty chat; nothing is sent before your "
        "first message.\n"
        "Bug fixes and stability improvements."
    ),
}

# Etats dans lesquels une soumission existe deja : ne rien refaire.
ALREADY_SUBMITTED = {
    "WAITING_FOR_REVIEW",
    "IN_REVIEW",
    "PENDING_APPLE_RELEASE",
    "PENDING_DEVELOPER_RELEASE",
    "PROCESSING_FOR_APP_STORE",
    "READY_FOR_SALE",
}


def asc(*args):
    """Lance app-store-connect avec --json et renvoie la liste des ressources."""
    out = subprocess.run(
        ["app-store-connect", *args, "--json"],
        check=True,
        stdout=subprocess.PIPE,
        text=True,
    ).stdout
    data = json.loads(out or "[]")
    return data if isinstance(data, list) else [data]


def state_of(version):
    attributes = version["attributes"]
    return attributes.get("appStoreState") or attributes.get("appVersionState")


def release_notes(locales):
    return [
        {
            "locale": locale,
            "whats_new": WHATS_NEW.get(locale.split("-")[0], WHATS_NEW["en"]),
        }
        for locale in locales
    ]


def main():
    version = os.environ["APP_BUILD_NAME"]
    number = os.environ["APP_BUILD_NUMBER"]

    apps = asc("apps", "list", "--bundle-id-identifier", BUNDLE_ID, "--strict-match-identifier")
    if len(apps) != 1:
        sys.exit(f"Application introuvable ou ambigue : {len(apps)}")
    app_id = apps[0]["id"]

    versions = asc("apps", "app-store-versions", app_id)
    for item in versions:
        print(f"version {item['attributes']['versionString']} : {state_of(item)}")

    target = [v for v in versions if v["attributes"]["versionString"] == version]
    if target and state_of(target[0]) in ALREADY_SUBMITTED:
        print(f"{version} deja soumise ({state_of(target[0])}), rien a faire.")
        return

    builds = asc(
        "builds", "list",
        "--app-id", app_id,
        "--pre-release-version", version,
        "--build-version-number", number,
    )
    if len(builds) != 1:
        sys.exit(f"Build {version} ({number}) introuvable dans App Store Connect : {len(builds)}")

    # Les nouveautes doivent etre remplies dans chaque langue de la fiche.
    published = [v for v in versions if state_of(v) == "READY_FOR_SALE"]
    source = (target or published or sys.exit("Aucune version de reference"))[0]
    localizations = asc("app-store-versions", "localizations", source["id"])
    locales = [item["attributes"]["locale"] for item in localizations]
    if not locales:
        sys.exit("Aucune langue trouvee sur la fiche App Store")
    print("langues : " + ", ".join(locales))

    with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False, encoding="utf-8") as handle:
        json.dump(release_notes(locales), handle, ensure_ascii=False)

    subprocess.run(
        [
            "app-store-connect", "builds", "submit-to-app-store", builds[0]["id"],
            "--version-string", version,
            "--release-type", "AFTER_APPROVAL",
            # Une version plus ancienne encore en attente chez Apple est remplacee.
            "--cancel-previous-submissions",
            "--app-store-version-localizations", f"@file:{handle.name}",
        ],
        check=True,
    )

    for item in asc("apps", "app-store-versions", app_id, "--version-string", version):
        print(f"RESULTAT version {version} : {state_of(item)}")


if __name__ == "__main__":
    main()
