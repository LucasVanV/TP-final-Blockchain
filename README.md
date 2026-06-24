# BilletChain

BilletChain est un smart contract permettant à une salle de concert de vendre et gérer ses billets directement sur la blockchain. Chaque billet est représenté par un NFT ERC721, ce qui garantit qu’il est unique, identifiable et transférable.

## Fonctionnalités

* Vente initiale de billets uniques sous forme de NFT ERC721.
* Nombre total de billets fixé au déploiement.
* Prix affiché en euros, payé en monnaie native de la blockchain.
* Conversion du prix via un oracle externe simulé dans les tests.
* Refus des paiements incorrects.
* Refus des données oracle invalides ou périmées.
* Mémorisation du prix d’achat initial de chaque billet.
* Revente entre particuliers avec plafond à 110 % du prix initial.
* Vérification de l’approbation ERC721 avant revente.
* Paiement exact obligatoire lors d’une revente.
* Crédit des fonds via un système de retrait manuel.
* Retrait sécurisé pour l’organisateur et les revendeurs.
* Protection contre la réentrance avec `ReentrancyGuard`.
* Événements pour suivre les achats, mises en vente, reventes et retraits.
* Fonction de consultation pour compter les billets actuellement en vente dans une liste donnée.

## Architecture

Le projet utilise Foundry.

```text
src/
  BilletChain.sol        Contrat principal

test/
  BilletChain.t.sol      Tests Foundry
  MockOracle.sol         Oracle simulé pour les tests

THEORIE.md              Réponses théoriques Q1 à Q5 + note de déploiement
```

## Choix techniques

### ERC721

Les billets sont représentés avec le standard ERC721 via OpenZeppelin, car chaque billet est unique et non interchangeable.

### Oracle

Un smart contract ne peut pas appeler directement une API externe. Le contrat utilise donc une interface `IEurNativeOracle` pour récupérer un taux euro vers monnaie native.

En test, cette dépendance est remplacée par `MockOracle`, ce qui permet de simuler :

* un taux valide ;
* un taux invalide ;
* une donnée périmée.

### Pull-payment

Les fonds ne sont pas envoyés automatiquement au moment d’une vente. Ils sont crédités dans `pendingWithdrawals`, puis chaque bénéficiaire appelle `withdraw()` pour récupérer son argent.

Ce choix limite les risques liés aux paiements directs et facilite la protection contre la réentrance.

## Installation

Installer les dépendances :

```bash
forge install
```

Si les dépendances sont utilisées comme submodules Git :

```bash
git submodule update --init --recursive
```

## Compilation

```bash
forge build
```

## Tests

Lancer tous les tests :

```bash
forge test
```

Lancer les tests avec le rapport de gas :

```bash
forge test --gas-report
```

Au moment du rendu, la suite contient 19 tests, incluant les cas de succès, les cas d’échec et un test fuzz bonus sur le plafond de revente.

## Points de sécurité

Le contrat applique plusieurs protections :

* paiement exact obligatoire avec `msg.value == price` ;
* oracle refusé si le taux est nul ou périmé ;
* retrait uniquement du solde de `msg.sender` ;
* solde mis à zéro avant l’envoi d’argent ;
* `nonReentrant` sur les fonctions sensibles ;
* approval ERC721 obligatoire avant qu’un billet puisse être revendu ;
* suppression du listing avant le transfert du NFT lors d’une revente.

## Bonus réalisé

Un test fuzz vérifie qu’aucune mise en vente ne peut dépasser le plafond de 110 % du prix d’achat initial, quelle que soit la valeur testée.

## Livrables

* `src/BilletChain.sol`
* `test/BilletChain.t.sol`
* `test/MockOracle.sol`
* `THEORIE.md`
* `README.md`
