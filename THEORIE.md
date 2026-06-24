# BilletChain — Réponses théoriques et note de déploiement

## Q1 — Fondamentaux

L’exécution d’un smart contract est déterministe car chaque nœud du réseau doit pouvoir rejouer exactement la même transaction et obtenir exactement le même résultat. Le contrat est exécuté par plusieurs nœuds indépendants, qui doivent tous arriver au même nouvel état de la blockchain.

C’est pour cette raison qu’un contrat ne peut pas appeler directement une API externe comme un taux de change, la météo ou un service de hasard. Si chaque nœud appelait une API HTTP, ils pourraient recevoir des réponses différentes selon le moment, la localisation ou l’état du service. Cela casserait le consensus. Pour intégrer une donnée du monde réel, il faut donc passer par un oracle, c’est-à-dire une source qui publie la donnée sur la blockchain sous forme lisible par le contrat.

Dans BilletChain, le taux euro vers monnaie native est fourni par une interface `IEurNativeOracle`. En test local, cette dépendance est remplacée par `MockOracle`, ce qui permet de simuler un taux valide, invalide ou périmé.

---

## Q2 — Cryptographie

Lorsqu’un spectateur achète un billet, il envoie une transaction signée avec sa clé privée. La clé privée sert à prouver que la transaction vient bien du propriétaire de l’adresse, sans jamais révéler cette clé au réseau.

La signature permet aux nœuds de vérifier cryptographiquement que l’émetteur est bien celui qui contrôle l’adresse utilisée. Le réseau utilise la clé publique associée pour vérifier la signature. Si la signature est valide, la transaction est acceptée comme provenant de cette adresse. La clé privée, elle, reste secrète et ne circule jamais sur la blockchain.

Dans BilletChain, cette logique permet au contrat d’utiliser `msg.sender` comme identité de l’utilisateur. Par exemple, quand un utilisateur appelle `buyTicket`, le billet est associé à `msg.sender`. Quand un vendeur appelle `listTicket`, le contrat vérifie qu’il est bien propriétaire du billet avec `ownerOf(tokenId) == msg.sender`.

---

## Q3 — Tokens

Le billet relève d’un standard de tokens uniques, car chaque billet représente une place ou un droit d’entrée identifiable. Deux billets ne sont pas forcément équivalents : ils peuvent avoir un identifiant différent, un historique différent, un propriétaire différent, et être revendus séparément.

Un standard de tokens interchangeables, comme ERC20, serait adapté si tous les tokens étaient équivalents entre eux. Par exemple, un jeton de fidélité, une monnaie interne ou un stablecoin peuvent être représentés par des tokens fongibles : 1 token d’un utilisateur vaut exactement 1 token d’un autre utilisateur.

Dans BilletChain, ERC721 est donc adapté car chaque ticket est un NFT avec son propre `tokenId`, son propriétaire, son prix d’achat initial et éventuellement son état de mise en vente.

---

## Q4 — Sécurité

Une première vulnérabilité importante est la réentrance. Elle peut apparaître lorsqu’un contrat envoie de l’argent à une adresse externe, et que cette adresse réappelle le contrat avant la fin de l’exécution. Pour s’en protéger, BilletChain utilise le pattern pull-payment : l’argent n’est pas envoyé automatiquement au moment d’une vente, il est crédité dans `pendingWithdrawals`. Ensuite, chaque utilisateur retire lui-même son solde avec `withdraw`.

La fonction `withdraw` met le solde de l’utilisateur à zéro avant l’appel externe avec `.call`. Cela respecte le principe checks-effects-interactions. De plus, les fonctions sensibles `buyTicket`, `buyResaleTicket` et `withdraw` utilisent `nonReentrant` via `ReentrancyGuard`.

Une deuxième vulnérabilité concerne les données externes non fiables ou périmées. Le prix payé dépend d’un taux de change externe. Si ce taux vaut zéro, est invalide ou trop ancien, un acheteur pourrait payer un montant incorrect. Pour éviter cela, BilletChain vérifie que le taux retourné par l’oracle est strictement positif, que la date `updatedAt` est valide, et que la donnée n’est pas plus ancienne que `maxRateAge`.

Le contrat protège aussi les paiements en imposant un paiement exact avec `msg.value == price`. Cela empêche un acheteur de payer moins que le prix attendu.

---

## Q5 — Gas

Une première décision pour réduire le coût en gas concerne la fonction `countTicketsOnSale`. Elle reçoit la liste des billets en `calldata`, ce qui évite de copier inutilement le tableau en mémoire. La longueur du tableau est stockée dans une variable locale `length`, ce qui évite de relire `tokenIds.length` à chaque tour de boucle. L’incrément utilise aussi `unchecked` car le compteur ne peut pas déborder dans un cas réaliste de boucle bornée par la longueur du tableau.

Une deuxième décision est d’éviter les écritures inutiles dans le storage. La fonction de consultation ne modifie aucun état : elle lit seulement les listings existants et compte les billets actuellement en vente. Les écritures storage sont réservées aux moments nécessaires : achat initial, mise en vente, achat de revente, suppression du listing et retrait.

Le contrat utilise également des mappings pour accéder directement aux informations importantes (`initialPurchasePrice`, `listings`, `pendingWithdrawals`) sans parcourir toute une collection de billets.

---

# Note de déploiement

Je déploierais BilletChain sur un réseau de test Ethereum compatible EVM, par exemple Sepolia. Ce réseau permet de tester le contrat dans des conditions proches d’un vrai réseau, sans utiliser de fonds réels.

Au déploiement, je passerais les paramètres suivants :

* `maxTickets` : le nombre total de billets disponibles pour l’événement, par exemple `100`.
* `ticketPriceEuros` : le prix nominal d’un billet en euros, par exemple `50`.
* `oracle` : l’adresse du contrat oracle fournissant le taux euro vers monnaie native.
* `maxRateAge` : la durée maximale acceptée pour la fraîcheur du taux, par exemple `1 days`.
* `organizer` : l’adresse wallet de l’organisateur, qui pourra retirer les fonds des ventes initiales.

Pour la source de taux de change, j’utiliserais en production un oracle décentralisé comme un price feed Chainlink disponible sur le réseau de test choisi. L’adresse exacte du price feed doit être récupérée dans la documentation officielle de Chainlink pour Sepolia. Si aucun feed EUR/native direct n’est disponible, il faudrait adapter l’oracle intermédiaire pour combiner plusieurs feeds disponibles, par exemple ETH/USD et EUR/USD, puis exposer au contrat BilletChain une fonction normalisée `getWeiPerEuro`.

En local, les tests utilisent `MockOracle`, ce qui permet de simuler facilement un taux valide, un taux invalide et une donnée périmée.
