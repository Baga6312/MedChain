# MedChain — guide simple du backend

Ce guide décrit le **code actuellement présent** dans le projet et relie les
notions du TP Django aux exemples MedChain. Il est écrit comme aide-mémoire
pour l'équipe et pour expliquer les choix techniques à l'oral.

> **À retenir :** le TP d'images et d'administration utilise un exemple de
> cinéma (`Movie`). MedChain est une application médicale : elle reprend les
> mêmes notions avec les profils, les patients, les rendez-vous et les images
> d'avatar. Le projet n'a pas de modèle `Movie`, de pages Django de films ni du
> filtre AJAX du TP. Le frontend de MedChain est une application React qui
> communique avec une API.

## 1. Le backend en une minute

Le backend est la partie serveur. Il reçoit des requêtes, vérifie les règles,
lit ou écrit des données dans PostgreSQL, puis renvoie une réponse JSON.

```text
Navigateur React
      |
      v
Passerelle Nginx (gateway)
      | /api/                 | /media/
      v                       v
Django + DRF              Fichiers d'images
      |
      v
PostgreSQL       Redis
 données          cache des tokens
```

Le chemin typique d'une requête est :

1. Une URL est reconnue dans `urls.py`.
2. Une vue (`views.py`) reçoit la requête.
3. Un serializer vérifie ou prépare les données.
4. Les modèles Django (`models.py`) utilisent l'ORM pour parler à PostgreSQL.
5. DRF renvoie une réponse JSON et un code HTTP.

## 2. Où se trouve quoi ?

```text
backend/
├── manage.py                   commandes Django
├── requirements.txt            bibliothèques Python
├── Dockerfile                  image du serveur Django
├── config/
│   ├── settings.py             configuration, apps, DB, médias, sécurité
│   ├── urls.py                 routes principales
│   ├── wsgi.py / asgi.py       points d'entrée des serveurs Django
│   ├── error_views.py          réponses JSON pour erreurs 404/500
│   ├── middleware.py           identifiant et journalisation des requêtes
│   └── logging_utils.py        format JSON des logs
└── healthcare/
    ├── apps.py                 initialisation de l'application
    ├── models.py               tables et relations
    ├── serializers.py          validation et conversion JSON
    ├── views.py                logique des routes API
    ├── urls.py                 routes de l'application
    ├── admin.py                écrans Django Admin personnalisés
    ├── signals.py              réactions automatiques aux événements Django
    ├── auth/                   connexion, tokens, profil et Google OAuth
    ├── generics/               règles CRUD réutilisables
    ├── blockchain/             intégrité, chiffrement et ancrage
    ├── management/commands/    commandes comme `seed`
    ├── migrations/             versions du schéma PostgreSQL
    └── tests/                  tests backend

frontend/                       application React/Vite
gateway/nginx.conf              aiguillage entre React, Django et les médias
docker-compose.yml              services locaux
```

## 3. Django, Django REST Framework et les serializers

### Django et DRF : quelle différence ?

- **Django** est le framework Python de base : configuration, utilisateurs,
  modèles, ORM, migrations, administration et middleware.
- **Django REST Framework (DRF)** ajoute les outils pour créer une API HTTP :
  vues API, permissions, authentification, parsers et réponses JSON.
- Dans ce projet, DRF est installé dans `backend/requirements.txt`, activé
  dans `INSTALLED_APPS` de `backend/config/settings.py`, et utilisé dans
  `healthcare/views.py` et `healthcare/serializers.py`.

Exemple de configuration DRF actuelle :

```python
REST_FRAMEWORK = {
    "DEFAULT_AUTHENTICATION_CLASSES": [
        "healthcare.auth.authentication.RedisFirstTokenAuthentication",
    ],
    "DEFAULT_PERMISSION_CLASSES": [
        "rest_framework.permissions.IsAuthenticated",
    ],
}
```

Cela signifie que les routes DRF demandent normalement un utilisateur
connecté. Les vues publiques de connexion et d'inscription remplacent cette
règle avec `AllowAny`.

### Le travail d'un serializer

Un serializer est un **traducteur et un contrôleur de données** entre les
objets Python/SQL et le JSON envoyé ou reçu par l'API.

Par exemple, ce serializer expose seulement ces champs d'un médecin :

```python
class DoctorSerializer(serializers.ModelSerializer):
    class Meta:
        model = Doctor
        fields = ["id", "name", "specialty"]
        read_only_fields = ["id"]
```

À la réception d'un POST, DRF peut vérifier les données avant de sauvegarder :

```python
serializer = DoctorSerializer(data=request.data)
serializer.is_valid(raise_exception=True)
doctor = serializer.save()
```

- `is_valid()` vérifie le type, les champs obligatoires et les règles de
  validation.
- `validated_data` contient les valeurs propres et validées.
- `save()` crée ou met à jour le modèle.
- `serializer.data` donne la représentation prête à être renvoyée en JSON.

MedChain ajoute aussi des règles métier dans certains serializers. Par
exemple, `AppointmentSerializer.validate()` vérifie qu'un patient n'a pas
deux rendez-vous actifs incompatibles. Mettre cette règle dans le serializer
permet de la vérifier pour les différentes opérations d'écriture.

Nuance utile à l'oral : les routes principales de patients et rendez-vous
utilisent des serializers, mais les vues du profil et de connexion construisent
parfois directement un dictionnaire avec `Response(...)`, car leur réponse
est personnalisée.

## 4. Modèles et PostgreSQL

Un modèle Django décrit une table. Les champs du modèle deviennent des
colonnes et les relations Django deviennent des relations SQL.

Exemples des modèles actuels :

- `UserProfile` : rôle, téléphone, adresse et avatar du compte Django.
- `Patient` et `Doctor` : dossiers patient et médecin.
- `Appointment` et `MedicalRecord` : rendez-vous et dossiers médicaux.
- `TreatmentEpisode`, `TreatmentPhase`, `TreatmentEvent` : parcours de soin,
  étapes et événements.
- `AuditLog` et `SecurityAlert` : audit et alertes.
- `Block`, `EpisodeKey` et `Anchor` : données liées à la chaîne d'intégrité.

Exemple de relation :

```python
class Appointment(models.Model):
    patient = models.ForeignKey(Patient, on_delete=models.CASCADE)
    doctor = models.ForeignKey(Doctor, on_delete=models.CASCADE)
    date = models.DateTimeField()
```

`ForeignKey` signifie qu'un rendez-vous est lié à un patient et à un médecin.
Django utilise l'ORM : on travaille avec des objets Python et Django construit
les requêtes SQL.

La configuration de la base se trouve dans `config/settings.py` :

```python
DATABASES = {
    "default": {
        "ENGINE": "django.db.backends.postgresql",
        "NAME": os.environ["DB_NAME"],
        "USER": os.environ["DB_USER"],
        "PASSWORD": os.environ["DB_PASSWORD"],
        "HOST": os.environ["DB_HOST"],
        "PORT": os.environ["DB_PORT"],
    }
}
```

En local, Docker Compose lance PostgreSQL 16 dans le service `db`. Le volume
Docker `pgdata` conserve les données quand le conteneur est redémarré. Les
identifiants sont lus depuis `.env`, jamais écrits en dur dans le code.

### Migrations : modèle Python vers tables SQL

Une migration est une instruction versionnée qui fait évoluer le schéma de la
base. Elle permet de partager les changements de tables entre les membres du
groupe.

```powershell
docker compose exec backend python manage.py makemigrations healthcare
docker compose exec backend python manage.py migrate
```

- `makemigrations` compare les modèles et prépare les fichiers de migration.
- `migrate` applique ces fichiers à PostgreSQL.

## 5. Images, Pillow et fichiers média

Le TP utilise un `ImageField` et demande Pillow. MedChain applique le même
principe à l'avatar du profil :

```python
avatar = models.ImageField(upload_to="avatars/", blank=True, null=True)
```

**Pillow** est la bibliothèque Python d'images requise par Django pour
travailler avec et valider les `ImageField`. Elle est installée par la
dépendance `Pillow` dans `backend/requirements.txt`.

Important : l'image n'est pas enregistrée comme une grosse cellule binaire
dans PostgreSQL. Django sauvegarde le fichier dans le stockage configuré et
la base garde le chemin relatif du fichier, par exemple
`avatars/photo.png`.

La configuration média vient de l'environnement :

```python
MEDIA_URL = os.environ["MEDIA_URL"]       # URL publique, ex. /media/
MEDIA_ROOT = os.environ["MEDIA_ROOT"]     # dossier physique, ex. /app/media
```

Le fichier `.env.example` donne les valeurs locales d'exemple :

```dotenv
MEDIA_ROOT=/app/media
MEDIA_URL=/media/
STORAGE_BACKEND=django.core.files.storage.FileSystemStorage
```

Dans Docker Compose, un volume `media` est monté sur `/app/media` pour Django.
La passerelle monte ce même volume en lecture seule sur `/media` et sert les
fichiers avec Nginx. Une URL telle que `/media/avatars/photo.png` peut donc
être chargée par le navigateur.

Le frontend envoie un fichier avec `multipart/form-data`. Le navigateur doit
construire lui-même l'en-tête `Content-Type` et sa boundary :

```javascript
const formData = new FormData();
formData.append("avatar", imageFile);

await fetch("/api/auth/profile/", {
  method: "PATCH",
  headers: { Authorization: `Token ${token}` },
  body: formData,
});
```

La vue `UpdateProfileView` accepte ce format avec les parsers DRF :

```python
parser_classes = [JSONParser, MultiPartParser, FormParser]

if "avatar" in request.FILES:
    profile.avatar = request.FILES["avatar"]
profile.save()
```

La réponse du profil inclut `avatar_url`, que React utilise dans la balise
`<img>`. La connexion Google peut aussi télécharger l'image de profil fournie
par Google et la sauvegarder dans le même `ImageField`.

### `media` et `static` ne sont pas la même chose

- **Media** : fichiers envoyés par les utilisateurs, par exemple les avatars.
  Ils sont conservés dans le volume `media`.
- **Static** : fichiers de l'application, comme CSS, JavaScript et icônes de
  l'admin. Le Dockerfile lance `collectstatic`; WhiteNoise sert les fichiers
  statiques du backend.

## 6. Django Admin et Jazzmin

Django Admin est l'interface HTML de gestion des données, généralement
accessible à `/admin/`. Ce n'est pas la même chose que l'API REST.

**Jazzmin** est une bibliothèque qui donne un thème plus moderne à
l'administration Django. Elle ne crée pas les modèles, ne remplace pas
PostgreSQL et ne fabrique pas les endpoints API. Pour qu'elle personnalise
l'admin, elle doit être placée avant `django.contrib.admin` :

```python
INSTALLED_APPS = [
    "jazzmin",
    "django.contrib.admin",
    # ...
]
```

La dépendance `django-jazzmin` est dans `backend/requirements.txt`.

Le décorateur `@admin.register(...)` inscrit un modèle dans l'admin. MedChain
personnalise notamment l'écran des profils et affiche un aperçu de l'avatar :

```python
@admin.register(UserProfile)
class UserProfileAdmin(admin.ModelAdmin):
    list_display = ("user", "role", "phone", "created_at")
    list_filter = ("role",)
    search_fields = ("user__username", "phone", "address")
    list_per_page = 10
    readonly_fields = ("image_preview",)
```

Les autres options de `ModelAdmin` répondent aux mêmes besoins que le TP :

- `list_display` choisit les colonnes du tableau.
- `list_filter` ajoute des filtres latéraux.
- `search_fields` ajoute une recherche.
- `list_per_page` règle le nombre de lignes par page.
- `readonly_fields` affiche un champ sans autoriser sa modification directe.

MedChain inscrit aussi les médecins, patients, rendez-vous, dossiers et
événements à l'admin. Le TP appelle l'exemple `Movie`; ici, l'aperçu d'image
est appliqué au profil utilisateur.

## 7. API : routes, vues et réponses

`config/urls.py` dirige les routes `/api/` vers `healthcare/urls.py`. Cette
dernière associe chaque URL à une vue.

Routes principales actuelles :

| Route | Utilité |
|---|---|
| `POST /api/auth/register/` | créer un compte |
| `POST /api/auth/login/` | se connecter et recevoir un token |
| `GET /api/auth/me/` | lire son profil connecté |
| `PATCH /api/auth/profile/` | modifier le profil, y compris l'avatar |
| `/api/auth/google/...` | démarrer ou terminer la connexion Google |
| `/api/patients/` | consulter et gérer les patients selon le rôle |
| `/api/doctors/` | consulter et gérer les médecins selon le rôle |
| `/api/appointments/` | consulter et gérer les rendez-vous |
| `/api/medical-records/` | consulter et gérer les dossiers médicaux |
| `/api/treatment-episodes/` | consulter ou demander un parcours de soin |
| `/api/treatment-episodes/<id>/timeline/` | lire la chronologie d'un parcours |
| `/api/treatment-episodes/<id>/phases/` | gérer les étapes du parcours |
| `/api/treatment-episodes/<id>/events/` | ajouter un événement |
| `/api/docs/` | documentation interactive Swagger |
| `/api/schema/` | schéma OpenAPI |

Les noms de méthodes HTTP se lisent ainsi : `GET` lit, `POST` crée, `PUT` ou
`PATCH` modifie, et `DELETE` supprime. Une réponse `200` signifie succès,
`201` création, `400` données refusées/invalides, `401` non connecté,
`403` connecté mais pas autorisé, et `404` ressource absente.

Une vue reçoit la requête HTTP et décide quoi faire. DRF fournit deux styles
visibles dans le projet :

- `APIView` pour des actions personnalisées, comme la connexion et le profil.
- `ModelViewSet` pour les opérations CRUD basées sur un modèle.

Un ViewSet peut rassembler plusieurs opérations REST autour d'une ressource.
Les routes `list` et `detail` sont reliées explicitement dans
`healthcare/urls.py`. Les vues vérifient aussi les rôles et filtrent les
objets visibles : un patient ne doit pas recevoir les données privées d'un
autre patient.

Pour voir les API dans un navigateur, ouvrir `http://localhost/api/docs/`
après avoir démarré Docker. Les endpoints métier sont protégés par
authentification; la documentation n'est pas un moyen de contourner ces
permissions.

## 8. Connexion et autorisations

Après une connexion email/mot de passe, le backend renvoie un token. Le client
l'envoie sur les requêtes protégées :

```http
Authorization: Token <token>
```

Le backend utilise `RedisFirstTokenAuthentication`. Il calcule le hash du
token, cherche d'abord l'identifiant utilisateur dans Redis, puis vérifie le
token enregistré dans PostgreSQL si nécessaire. Le token brut n'est pas la
valeur enregistrée dans `SessionToken`; les tokens expirent après une heure.
Redis sert ici de cache, PostgreSQL reste la base des comptes/tokens.

Les rôles sont `patient`, `doctor` et `admin`. Les vues combinent
`IsAuthenticated`, les rôles du profil et les filtres de queryset pour décider
qui peut lire ou modifier chaque ressource. L'admin Django (`is_staff`) est
également reconnu dans les contrôles d'administration de l'API.

Google OAuth est optionnel et se configure avec des variables dédiées dans
`.env`. Le navigateur est redirigé vers Google puis revient à l'URL de
callback. Ne pas publier les secrets Google, les mots de passe ou
`DJANGO_SECRET_KEY`.

## 9. Fonctionnalités avancées MedChain

Quand un `TreatmentEvent` est créé, le signal Django `post_save` dans
`healthcare/signals.py` demande à `healthcare/blockchain/chain.py` d'ajouter
un bloc à la chaîne correspondant au patient ou au médecin. Les blocs sont
reliés par des hashes; les tests vérifient que des modifications sont
détectables. Le modèle `Block` empêche ensuite sa modification ou suppression
par les méthodes `save()` et `delete()`.

Le contenu préparé pour cette chaîne est chiffré avec AES-GCM dans
`blockchain/crypto.py`. Il y a également un essai d'ancrage externe après la
transaction de base de données. Si ce service externe n'est pas disponible,
l'échec est journalisé. Pour être précis à l'oral : ce code est un ledger
local avec un mécanisme d'ancrage; il ne faut pas le présenter comme un réseau
public blockchain avec consensus.

Le chiffrement mentionné ici concerne le payload de la chaîne. Cela ne veut
pas dire que toutes les colonnes médicales de PostgreSQL sont automatiquement
chiffrées.

## 10. Paramètres et middleware

La configuration Django est centralisée dans `backend/config/settings.py`.
Les valeurs propres à chaque machine viennent de `.env`, construit à partir
de `.env.example`. `docker-compose.yml` transmet ces variables au conteneur.
Les accès avec `os.environ["..."]` sont des paramètres requis : Django
s'arrête clairement si l'un d'eux manque.

Paramètres importants :

- `DJANGO_SECRET_KEY`, `DJANGO_DEBUG`, `DJANGO_ALLOWED_HOSTS` : sécurité et
  mode de lancement Django.
- `DB_NAME`, `DB_USER`, `DB_PASSWORD`, `DB_HOST`, `DB_PORT` : connexion
  PostgreSQL.
- `REDIS_URL` : cache des tokens.
- `MEDIA_ROOT`, `MEDIA_URL`, `STORAGE_BACKEND` : fichiers uploadés.
- `GOOGLE_OAUTH_*` : configuration Google facultative.
- `LOG_LEVEL`, `LOG_SERVICE_NAME`, `LOG_ENVIRONMENT` : journalisation.

Les middleware sont des couches traversées par les requêtes et réponses.
MedChain utilise le middleware de sécurité Django, WhiteNoise, puis son
`RequestLoggingMiddleware`. Ce dernier donne un identifiant à chaque requête,
ajoute `X-Request-ID` à la réponse et écrit le statut/la durée dans les logs.

## 11. Docker Compose : comment les services se parlent

Depuis la racine du dépôt :

```powershell
Copy-Item .env.example .env
# Remplacer les valeurs d'exemple dans .env avant le lancement.
docker compose up --build -d
docker compose ps
```

Services du Compose actuel :

- `db` : PostgreSQL 16; volume `pgdata`.
- `redis` : cache et persistance Redis; volume `redisdata`.
- `backend` : installe les bibliothèques Python, collecte les fichiers static,
  applique les migrations, lance les données de démonstration et démarre
  Gunicorn.
- `frontend` : compile React/Vite puis sert le site avec Nginx.
- `gateway` : point d'entrée HTTP; envoie `/api/`, `/admin/` et `/static/` vers
  Django, `/media/` vers le volume média, et les autres pages vers React.

URLs habituelles si les ports de `.env` gardent leurs valeurs d'exemple :

- Site : `http://localhost/`
- Admin Django : `http://localhost/admin/`
- API : `http://localhost/api/`
- Swagger : `http://localhost/api/docs/`

La commande `seed` crée des comptes et des données de démonstration à partir
des variables `MEDCHAIN_ADMIN_*` et `MEDCHAIN_DEMO_PASSWORD`. Les mots de
passe réels restent dans `.env`; ne pas les copier dans Git ou dans un rapport.

Commandes utiles :

```powershell
docker compose logs -f backend
docker compose exec backend python manage.py check
docker compose exec backend python manage.py test healthcare.tests
docker compose down
```

## 12. Questions possibles à l'oral

**Où avez-vous utilisé Django REST Framework ?**

Dans `requirements.txt` pour l'installation, dans `INSTALLED_APPS` pour
l'activer, puis dans `views.py` et `serializers.py` pour les endpoints JSON.
Les permissions et l'authentification DRF sont configurées dans `settings.py`.

**À quoi sert un serializer ?**

Il convertit les objets du modèle en JSON et vérifie les données entrantes
avant que la vue les enregistre. Il peut aussi appliquer une règle métier.

**Où l'image est-elle stockée ?**

`ImageField` utilise le stockage Django configuré. Le fichier va dans
`MEDIA_ROOT/avatars/`; PostgreSQL conserve son chemin relatif. En Docker, le
volume `media` garde les fichiers, puis Nginx les sert sous `MEDIA_URL`.

**Pourquoi Pillow ?**

Parce que Django s'appuie sur Pillow pour traiter et valider les champs
`ImageField`. Pillow ne choisit pas le dossier de stockage; ce sont
`MEDIA_ROOT`, le backend de stockage et les volumes qui le font.

**À quoi sert Jazzmin ?**

À changer l'apparence de Django Admin. Il ne remplace ni Django Admin, ni les
modèles, ni DRF.

**À quoi sert PostgreSQL ?**

À conserver durablement les données structurées. Django parle à PostgreSQL
avec l'ORM; `migrate` crée ou met à jour les tables.

**Quelle est la différence entre un modèle et un serializer ?**

Le modèle décrit les données sauvegardées en base. Le serializer décrit les
champs et validations utilisés à la frontière de l'API JSON.

**Pourquoi séparer `media` et `static` ?**

`media` contient les fichiers envoyés pendant l'utilisation du site. `static`
contient les fichiers nécessaires à l'application et à l'admin.

**Est-ce que ce dépôt implémente tout le TP Movie ?**

Non. Il démontre les notions réutilisées — `ImageField`, Pillow, médias,
admin personnalisé, REST, serializers et PostgreSQL — dans une application
médicale. Le modèle `Movie`, les formulaires/pages Django de films et le
filtrage AJAX sans rechargement du TP ne sont pas présents.

## 13. Tests

Les tests backend sont dans `backend/healthcare/tests/`. Ils couvrent
notamment les règles de chronologie, les chaînes d'intégrité, le chiffrement
et le contrat de réponse de l'avatar. Les tests utilisent la base de test
Django configurée pour PostgreSQL.

```powershell
docker compose exec backend python manage.py test healthcare.tests
```

Le guide décrit le code en place; pour les dernières routes et paramètres,
les sources à consulter sont `backend/healthcare/urls.py`,
`backend/healthcare/views.py` et `backend/config/settings.py`.
