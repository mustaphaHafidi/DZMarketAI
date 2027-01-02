#!/usr/bin/env python3
"""Verifie DZMarket de l'exterieur et envoie un e-mail en cas de panne.

Lance toutes les 5 minutes par systemd sur dzm-db-01. Aucun secret ici : les
reglages d'envoi viennent de mail.env (voir docs/agent/monitoring.md).
"""
import json
import os
import smtplib
import socket
import ssl
import sys
import time
import urllib.request
from datetime import datetime, timezone
from email.message import EmailMessage
from email.utils import formataddr, formatdate, make_msgid
from pathlib import Path
from zoneinfo import ZoneInfo

APP = os.environ.get("SURVEILLANCE_APP", "https://app.dzmarket.pro")
WWW = "https://www.dzmarket.pro/"
HOSTS = ("app.dzmarket.pro", "www.dzmarket.pro", "api.dzmarket.pro")
PREFIX = os.environ.get("SURVEILLANCE_PREFIXE", "")
TRIES = int(os.environ.get("SURVEILLANCE_ESSAIS", "3"))
PAUSE = 45  # Un redemarrage de serveur (~40 s) ne doit pas alerter.
REMINDER = 6 * 3600
CERT_DAYS = 10


def get(url, **headers):
    headers["User-Agent"] = "DZMarket-surveillance"
    with urllib.request.urlopen(
        urllib.request.Request(url, headers=headers), timeout=20
    ) as response:
        return response.read(), response.headers.get("Content-Type", "")


def check():
    """Renvoie {partie: raison} pour tout ce qui ne repond pas."""
    failures = {}

    def attempt(name, action):
        try:
            return action()
        except Exception as error:  # Toute erreur compte comme une panne.
            failures[name] = f"{type(error).__name__} : {error}"[:200]

    attempt("site de l'application", lambda: json.loads(get(f"{APP}/version.json")[0])["version"])
    attempt("site www", lambda: get(WWW))

    # Cle publique, servie a chaque visiteur par le site lui-meme.
    def public_config():
        config = json.loads(get(f"{APP}/config.json")[0].decode("utf-8-sig"))
        return config["supabaseUrl"], config["supabaseAnonKey"]

    config = attempt("configuration du site", public_config)
    if config:
        api, key = config
        attempt("connexion des comptes", lambda: get(f"{api}/auth/v1/health", apikey=key))
        query = (
            "products?select=image_url&moderation_status=eq.approved&is_archived=eq.false"
            "&image_url=not.is.null&order=created_at.desc&limit=1"
        )
        rows = attempt(
            "base de donnees",
            lambda: json.loads(get(f"{api}/rest/v1/{query}", apikey=key)[0])[0]["image_url"],
        )
        if rows:

            def photo():
                kind = get(rows)[1]
                if not kind.startswith("image/"):
                    raise ValueError(f"type recu {kind}")

            attempt("photos", photo)

    for host in HOSTS:

        def certificate(host=host):
            with socket.create_connection((host, 443), timeout=20) as raw:
                with ssl.create_default_context().wrap_socket(raw, server_hostname=host) as tls:
                    end = ssl.cert_time_to_seconds(tls.getpeercert()["notAfter"])
            days = int((end - time.time()) / 86400)
            if days < CERT_DAYS:
                raise ValueError(f"expire dans {days} jours")

        attempt(f"certificat {host}", certificate)
    return failures


def settings():
    path = Path(os.environ["CREDENTIALS_DIRECTORY"]) / "mail.env"
    lines = (line.split("=", 1) for line in path.read_text().splitlines() if "=" in line)
    return {name.strip(): value.strip() for name, value in lines}


def send(subject, body):
    mail = settings()
    message = EmailMessage()
    message["Subject"] = PREFIX + subject
    message["From"] = formataddr(("DZMarket surveillance", mail["SMTP_ADMIN_EMAIL"]))
    message["To"] = mail["ALERT_TO"]
    message["Date"] = formatdate()
    message["Message-ID"] = make_msgid(domain="dzmarket.pro")
    message.set_content(body)
    with smtplib.SMTP(mail["SMTP_HOST"], int(mail["SMTP_PORT"]), timeout=30) as smtp:
        smtp.starttls(context=ssl.create_default_context())
        smtp.login(mail["SMTP_USER"], mail["SMTP_PASS"])
        smtp.send_message(message)
    print("e-mail envoye :", message["Subject"])


def clock(seconds):
    when = datetime.fromtimestamp(seconds, timezone.utc).astimezone(ZoneInfo("Africa/Algiers"))
    return when.strftime("%d/%m/%Y a %H:%M")


def main():
    state_file = Path(os.environ["STATE_DIRECTORY"]) / "etat.json"
    state = json.loads(state_file.read_text()) if state_file.exists() else {}
    started = time.time()

    for number in range(1, TRIES + 1):
        failures = check()
        if not failures:
            break
        print(f"essai {number} en echec :", "; ".join(f"{k} ({v})" for k, v in failures.items()))
        if number < TRIES:
            time.sleep(PAUSE)

    now = time.time()
    if failures:
        since = state.get("since", started)
        if now - state.get("mailed", 0) < REMINDER:
            return
        listing = "\n".join(f"- {name} : {reason}" for name, reason in failures.items())
        send(
            "DZMarket en panne : " + ", ".join(failures),
            f"Ne repond pas depuis le {clock(since)} (heure d'Alger) :\n\n{listing}\n\n"
            f"A faire : ouvrir {APP} pour verifier, puis prevenir la personne qui gere le serveur.\n"
            "Un rappel part toutes les 6 heures tant que la panne dure, et un message au retour.\n",
        )
        # Ecrit apres l'envoi : si l'e-mail echoue, le passage suivant recommence.
        state_file.write_text(json.dumps({"since": since, "mailed": now}))
    elif state:
        minutes = round((now - state["since"]) / 60)
        send(
            "DZMarket fonctionne de nouveau",
            f"Tout repond depuis le {clock(now)} (heure d'Alger), apres environ {minutes} minutes de panne.\n",
        )
        state_file.unlink()
    else:
        print("tout repond")


if __name__ == "__main__":
    if sys.argv[1:] == ["--essai-e-mail"]:
        send("Essai de la surveillance DZMarket", "La surveillance peut t'ecrire. Rien a faire.\n")
    else:
        main()
