# Politique de confidentialité de l’application MadaCommerce

*Dernière mise à jour : 11 décembre 2026.* [English version](PRIVACY.md)

L’application MadaCommerce permet aux membres d’une boutique de gérer son catalogue depuis leur téléphone. Elle est publiée par Nampoina Razafindralaisa en logiciel libre, sous [licence publique Mozilla 2.0](LICENSE).

**En bref :** l’application ne communique qu’avec la boutique à laquelle vous vous connectez. Elle n’envoie rien à l’éditeur de l’application ni à aucune autre entreprise. Elle ne contient ni publicité, ni mesure d’audience, ni pistage.

## La boutique est responsable de vos données

L’application fonctionne avec une boutique : un site WordPress avec WooCommerce et l’extension MadaCommerce, géré par un commerçant sur son propre hébergement. Tout ce que vous saisissez dans l’application va sur ce site, et y est conservé sous la responsabilité du propriétaire de la boutique, selon sa propre politique de confidentialité. L’éditeur de l’application n’y a pas accès.

## Les données traitées par l’application

| Donnée | Pourquoi | Où elle va |
|---|---|---|
| Adresse de la boutique | Pour joindre la boutique. | Conservée sur le téléphone, pour être proposée à la prochaine connexion. |
| Adresse e-mail et mot de passe de votre compte | Pour vous connecter. | Envoyés à la boutique à la connexion, en HTTPS. Le mot de passe n’est jamais conservé sur le téléphone. |
| Modèle du téléphone, par exemple « Samsung SM-A515F » | Pour que vous reconnaissiez ce téléphone dans la liste de vos sessions. | Envoyé à la boutique à la connexion. |
| Jetons de session, votre nom, votre adresse e-mail et votre rôle dans la boutique | Pour garder votre session ouverte. | Conservés sur le téléphone dans le stockage sécurisé du système (Android Keystore, trousseau iOS), pour ce téléphone seulement. Ils sont effacés à la déconnexion. |
| Produits, catégories, attributs, réglages de la boutique, membres et invitations | Pour gérer la boutique. | Envoyés à la boutique et lus depuis celle-ci. Les membres et les invitations ne sont montrés qu’aux Owners. |
| Photos | Pour ajouter des images aux produits, aux variations et aux catégories. | Envoyées à la boutique, après réduction, uniquement quand vous choisissez ou prenez une photo. |

L’application se connecte uniquement en HTTPS : elle refuse une adresse de boutique en clair (HTTP), pour que votre mot de passe et vos sessions ne circulent jamais sans chiffrement.

Les sauvegardes du téléphone sont désactivées pour l’application : votre session n’est pas copiée sur un autre téléphone.

## Autorisations

- **Internet**, pour joindre la boutique.
- **Appareil photo et photos** : quand vous choisissez de prendre ou de sélectionner une photo, l’application ouvre l’appareil photo ou le sélecteur de photos du système, et ne reçoit que la photo prise ou choisie. Elle ne parcourt pas vos photos.

Une photo garde les informations que votre appareil photo y a enregistrées, comme la date, et le lieu quand la localisation est activée dans les réglages de l’appareil photo. Désactivez-la si vous ne voulez pas publier le lieu avec les images de vos produits.

## Ce que l’application ne fait pas

- Elle n’envoie aucune donnée à l’éditeur de l’application ni à aucune autre entreprise.
- Elle ne contient aucune bibliothèque de publicité, de mesure d’audience, de rapport de plantage ou de pistage.
- Elle ne vend ni ne partage aucune donnée.
- Elle ne crée aucun compte : les comptes sont créés par la boutique, sur le site web.

## Vos droits

Votre compte et les données de la boutique se trouvent sur le site de la boutique. Pour les consulter, les corriger ou les supprimer, contactez le propriétaire de la boutique. La déconnexion efface ce que l’application conservait sur le téléphone, sauf l’adresse de la boutique ; la désinstallation efface tout.

## Enfants

L’application est destinée aux commerçants et à leurs collaborateurs. Elle ne s’adresse pas aux enfants.

## Modifications

Les modifications de cette politique sont publiées sur cette page, avec une nouvelle date. Leur historique est public dans le dépôt.

## Contact

Pour toute question sur cette politique, ouvrez un ticket dans le [dépôt de l’application](https://github.com/NampoinaRal/mada-commerce-app/issues), ou écrivez à l’adresse e-mail indiquée sur la page Google Play de l’application. Pour signaler une faille de sécurité, suivez [SECURITY.md](SECURITY.md).
