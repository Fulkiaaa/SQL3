-- =====================================================================
-- SYSTÈME DE BIBLIOTHÈQUE EN SQL3 (SQL:1999 OBJET-RELATIONNEL)
-- Syntaxe conforme au cours "L'objet-relationnel et SQL3"
-- =====================================================================

-- =====================================================================
-- 1. TYPES UTILISATEUR (ADT)
-- =====================================================================

-- 1.1 Type composite ADRESSE (sans OID, c'est une valeur)
CREATE TYPE ADRESSE WITHOUT OID (
    RUE         CHAR(50),
    CODEPOST    INT,
    VILLE       CHAR(30),
    PAYS        CHAR(30),
    FUNCTION DEPT(A ADRESSE) RETURNS (VARCHAR)
    END FUNCTION
);

-- 1.2 Type énuméré ETAT_EXEMPLAIRE
CREATE TYPE ETAT_EXEMPLAIRE (NEUF, BON, USE, ABIME, PERDU);

-- 1.3 Type énuméré GENRE_LIVRE
CREATE TYPE GENRE_LIVRE (ROMAN, ESSAI, BD, POESIE, SCIENCE, JEUNESSE, HISTOIRE);

-- 1.4 Type AUTEUR avec OID (sera référencé par les livres)
CREATE TYPE AUTEUR WITH OID VISIBLE (
    ID_AUTEUR       INT,
    NOM             VARCHAR,
    PRENOM          VARCHAR,
    NATIONALITE     VARCHAR,
    DATE_NAISSANCE  DATE,
    DATE_DECES      DATE,
    FUNCTION AGE_AUTEUR(A AUTEUR) RETURNS (INT)
    { CALCUL DE L'AGE DE L'AUTEUR }
    END FUNCTION
);

-- 1.5 Type UTILISATEUR avec OID, contenant une adresse composite
CREATE TYPE UTILISATEUR WITH OID VISIBLE (
    ID_UTILISATEUR  INT,
    NOM             VARCHAR,
    PRENOM          VARCHAR,
    EMAIL           VARCHAR,
    ADRESSE         ADRESSE,
    TELEPHONES      SET(VARCHAR),
    DATE_INSCRIPTION DATE,
    FUNCTION NB_EMPRUNTS_ACTIFS(U UTILISATEUR) RETURNS (INT)
    { COMPTE LES EMPRUNTS NON RETOURNES }
    END FUNCTION
);

-- 1.6 Sous-type ETUDIANT (héritage de UTILISATEUR)
CREATE TYPE ETUDIANT UNDER UTILISATEUR (
    NUMERO_ETUDIANT VARCHAR,
    ETABLISSEMENT   VARCHAR,
    CYCLE           VARCHAR
);

-- 1.7 Sous-type ENSEIGNANT (héritage de UTILISATEUR)
CREATE TYPE ENSEIGNANT UNDER UTILISATEUR (
    DISCIPLINE      VARCHAR,
    ETABLISSEMENT   VARCHAR
);

-- 1.8 Type LIVRE avec OID, contenant un ensemble de références vers AUTEUR
CREATE TYPE LIVRE WITH OID VISIBLE (
    ISBN                CHAR(13),
    TITRE               VARCHAR,
    ANNEE_PUBLICATION   INT,
    GENRE               GENRE_LIVRE,
    EDITEUR             VARCHAR,
    NB_PAGES            INT,
    AUTEURS             SET(REF(AUTEUR)),
    FUNCTION NB_EXEMPLAIRES_DISPO(L LIVRE) RETURNS (INT)
    { COMPTE LES EXEMPLAIRES DONT DISPONIBLE = TRUE }
    END FUNCTION
);

-- 1.9 Type EXEMPLAIRE avec OID, référence vers LIVRE (composition)
CREATE TYPE EXEMPLAIRE WITH OID VISIBLE (
    ID_EXEMPLAIRE   INT,
    CODE_BARRE      VARCHAR,
    LIVRE_REF       REF(LIVRE),
    ETAT            ETAT_EXEMPLAIRE,
    DATE_ACQUISITION DATE,
    DISPONIBLE      BOOLEAN,
    FUNCTION MARQUER_EMPRUNTE(E EXEMPLAIRE)
    { UPDATE EXEMPLAIRES SET DISPONIBLE = FALSE WHERE EXEMPLAIRE.OID = E }
    END FUNCTION
);

-- 1.10 Type EMPRUNT avec OID, références vers UTILISATEUR et EXEMPLAIRE
CREATE TYPE EMPRUNT WITH OID VISIBLE (
    ID_EMPRUNT          INT,
    UTILISATEUR_REF     REF(UTILISATEUR),
    EXEMPLAIRE_REF      REF(EXEMPLAIRE),
    DATE_EMPRUNT        DATE,
    DATE_RETOUR_PREVUE  DATE,
    DATE_RETOUR_REELLE  DATE,
    FUNCTION EST_EN_RETARD(E EMPRUNT) RETURNS (BOOLEAN)
    { RETURN (DATE_RETOUR_REELLE IS NULL AND CURRENT_DATE > DATE_RETOUR_PREVUE) }
    END FUNCTION,
    FUNCTION DUREE_EMPRUNT(E EMPRUNT) RETURNS (INT)
    { RETURN (COALESCE(DATE_RETOUR_REELLE, CURRENT_DATE) - DATE_EMPRUNT) }
    END FUNCTION
);

-- =====================================================================
-- 2. TABLES
-- =====================================================================

-- Création directe à partir des types objet
CREATE TABLE AUTEURS OF AUTEUR;

CREATE TABLE UTILISATEURS OF UTILISATEUR;

-- Héritage de table : les étudiants et enseignants sont des utilisateurs
CREATE TABLE ETUDIANTS UNDER UTILISATEURS
    WITH (NUMERO_ETUDIANT VARCHAR, ETABLISSEMENT VARCHAR, CYCLE VARCHAR);

CREATE TABLE ENSEIGNANTS UNDER UTILISATEURS
    WITH (DISCIPLINE VARCHAR, ETABLISSEMENT VARCHAR);

CREATE TABLE LIVRES OF LIVRE;

CREATE TABLE EXEMPLAIRES OF EXEMPLAIRE;

CREATE TABLE EMPRUNTS OF EMPRUNT;

-- =====================================================================
-- 3. PROCÉDURES STOCKÉES (SQL/PSM)
-- =====================================================================

-- 3.1 Emprunter un exemplaire
CREATE PROCEDURE EMPRUNTER (
    P_UTILISATEUR REF(UTILISATEUR),
    P_EXEMPLAIRE  REF(EXEMPLAIRE)
)
{
    -- Vérifier disponibilité
    IF P_EXEMPLAIRE->DISPONIBLE = TRUE THEN
        INSERT INTO EMPRUNTS VALUES (
            NEXTVAL('SEQ_EMPRUNT'),
            P_UTILISATEUR,
            P_EXEMPLAIRE,
            CURRENT_DATE,
            CURRENT_DATE + INTERVAL '21' DAY,
            NULL
        );
        UPDATE EXEMPLAIRES SET DISPONIBLE = FALSE
        WHERE EXEMPLAIRES.OID = P_EXEMPLAIRE;
    END IF;
}
END PROCEDURE;

-- 3.2 Retourner un exemplaire
CREATE PROCEDURE RETOURNER (P_EMPRUNT REF(EMPRUNT))
{
    UPDATE EMPRUNTS SET DATE_RETOUR_REELLE = CURRENT_DATE
    WHERE EMPRUNTS.OID = P_EMPRUNT;
    UPDATE EXEMPLAIRES SET DISPONIBLE = TRUE
    WHERE EXEMPLAIRES.OID = P_EMPRUNT->EXEMPLAIRE_REF;
}
END PROCEDURE;

-- =====================================================================
-- 4. JEU DE DONNÉES D'EXEMPLE
-- =====================================================================

-- 4.1 Auteurs
INSERT INTO AUTEURS VALUES (1, 'Hugo',     'Victor',     'Française', DATE '1802-02-26', DATE '1885-05-22');
INSERT INTO AUTEURS VALUES (2, 'Camus',    'Albert',     'Française', DATE '1913-11-07', DATE '1960-01-04');
INSERT INTO AUTEURS VALUES (3, 'Tolkien',  'J.R.R.',     'Anglaise',  DATE '1892-01-03', DATE '1973-09-02');
INSERT INTO AUTEURS VALUES (4, 'Rowling',  'J.K.',       'Anglaise',  DATE '1965-07-31', NULL);
INSERT INTO AUTEURS VALUES (5, 'Ernaux',   'Annie',      'Française', DATE '1940-09-01', NULL);
INSERT INTO AUTEURS VALUES (6, 'Houellebecq','Michel',   'Française', DATE '1956-02-26', NULL);

-- 4.2 Utilisateurs (en utilisant le constructeur ADRESSE)
INSERT INTO UTILISATEURS VALUES (
    1, 'Martin', 'Sophie', 'sophie.martin@mail.com',
    ADRESSE('12 rue de la Cathédrale', 76000, 'Rouen', 'France'),
    SET('0612345678'),
    DATE '2024-09-15'
);

INSERT INTO UTILISATEURS VALUES (
    2, 'Dubois', 'Pierre', 'pierre.dubois@mail.com',
    ADRESSE('5 boulevard des Belges', 76100, 'Rouen', 'France'),
    SET('0698765432', '0235123456'),
    DATE '2024-10-02'
);

-- 4.3 Étudiants (sous-table)
INSERT INTO ETUDIANTS VALUES (
    3, 'Leroy', 'Fulkia', 'fulkia.leroy@mail.com',
    ADRESSE('3 place du Vieux Marché', 76000, 'Rouen', 'France'),
    SET('0611223344'),
    DATE '2025-01-10',
    'E2025-0042', 'CMA Normandie', 'Mastère 2'
);

-- 4.4 Enseignants (sous-table)
INSERT INTO ENSEIGNANTS VALUES (
    4, 'Bernard', 'Claire', 'claire.bernard@univ-rouen.fr',
    ADRESSE('8 rue Jeanne d''Arc', 76000, 'Rouen', 'France'),
    SET('0235445566'),
    DATE '2023-09-01',
    'Informatique', 'Université de Rouen'
);

-- 4.5 Livres (avec ensemble de références vers les auteurs)
INSERT INTO LIVRES VALUES (
    '9782070409228', 'Les Misérables', 1862, ROMAN, 'Gallimard', 1900,
    SET(SELECT REF(A) FROM AUTEURS A WHERE A.ID_AUTEUR = 1)
);

INSERT INTO LIVRES VALUES (
    '9782070360024', 'L''Étranger', 1942, ROMAN, 'Gallimard', 186,
    SET(SELECT REF(A) FROM AUTEURS A WHERE A.ID_AUTEUR = 2)
);

INSERT INTO LIVRES VALUES (
    '9782266154116', 'Le Seigneur des Anneaux', 1954, ROMAN, 'Pocket', 1216,
    SET(SELECT REF(A) FROM AUTEURS A WHERE A.ID_AUTEUR = 3)
);

INSERT INTO LIVRES VALUES (
    '9782070643097', 'Les Années', 2008, ESSAI, 'Gallimard', 254,
    SET(SELECT REF(A) FROM AUTEURS A WHERE A.ID_AUTEUR = 5)
);

-- 4.6 Exemplaires (plusieurs exemplaires par livre)
INSERT INTO EXEMPLAIRES VALUES (
    101, 'BIB-001-A',
    (SELECT REF(L) FROM LIVRES L WHERE L.ISBN = '9782070409228'),
    BON, DATE '2020-03-15', TRUE
);
INSERT INTO EXEMPLAIRES VALUES (
    102, 'BIB-001-B',
    (SELECT REF(L) FROM LIVRES L WHERE L.ISBN = '9782070409228'),
    USE, DATE '2018-06-20', TRUE
);
INSERT INTO EXEMPLAIRES VALUES (
    103, 'BIB-002-A',
    (SELECT REF(L) FROM LIVRES L WHERE L.ISBN = '9782070360024'),
    NEUF, DATE '2024-01-10', TRUE
);
INSERT INTO EXEMPLAIRES VALUES (
    104, 'BIB-003-A',
    (SELECT REF(L) FROM LIVRES L WHERE L.ISBN = '9782266154116'),
    BON, DATE '2022-09-05', FALSE
);
INSERT INTO EXEMPLAIRES VALUES (
    105, 'BIB-004-A',
    (SELECT REF(L) FROM LIVRES L WHERE L.ISBN = '9782070643097'),
    NEUF, DATE '2024-11-30', TRUE
);

-- 4.7 Emprunts
INSERT INTO EMPRUNTS VALUES (
    1001,
    (SELECT REF(U) FROM UTILISATEURS U WHERE U.ID_UTILISATEUR = 3),
    (SELECT REF(E) FROM EXEMPLAIRES E WHERE E.ID_EXEMPLAIRE = 104),
    DATE '2026-04-20', DATE '2026-05-11', NULL  -- en cours
);
INSERT INTO EMPRUNTS VALUES (
    1002,
    (SELECT REF(U) FROM UTILISATEURS U WHERE U.ID_UTILISATEUR = 1),
    (SELECT REF(E) FROM EXEMPLAIRES E WHERE E.ID_EXEMPLAIRE = 101),
    DATE '2026-03-15', DATE '2026-04-05', DATE '2026-04-03'  -- retourné à temps
);
INSERT INTO EMPRUNTS VALUES (
    1003,
    (SELECT REF(U) FROM UTILISATEURS U WHERE U.ID_UTILISATEUR = 2),
    (SELECT REF(E) FROM EXEMPLAIRES E WHERE E.ID_EXEMPLAIRE = 103),
    DATE '2026-02-01', DATE '2026-02-22', DATE '2026-03-10'  -- retourné en retard
);

-- =====================================================================
-- 5. EXEMPLES DE REQUÊTES EXPLOITANT LES FONCTIONNALITÉS SQL3
-- =====================================================================

-- R1 : Notation pointée composée + parcours de référence
-- "Noms et villes des utilisateurs habitant Rouen"
SELECT U.NOM, U.ADRESSE..VILLE
FROM UTILISATEURS U
WHERE U.ADRESSE..VILLE = 'Rouen';

-- R2 : Parcours de référence (->) pour atteindre l'utilisateur depuis un emprunt
-- "Qui a actuellement un emprunt en cours ?"
SELECT E.UTILISATEUR_REF->NOM, E.UTILISATEUR_REF->PRENOM, E.DATE_EMPRUNT
FROM EMPRUNTS E
WHERE E.DATE_RETOUR_REELLE IS NULL;

-- R3 : Double parcours de référence (emprunt -> exemplaire -> livre)
-- "Titres des livres actuellement empruntés"
SELECT E.EXEMPLAIRE_REF->LIVRE_REF->TITRE
FROM EMPRUNTS E
WHERE E.DATE_RETOUR_REELLE IS NULL;

-- R4 : Appel de fonction dans la clause WHERE
-- "Emprunts actuellement en retard"
SELECT E.ID_EMPRUNT, E.UTILISATEUR_REF->NOM, EST_EN_RETARD(E)
FROM EMPRUNTS E
WHERE EST_EN_RETARD(E) = TRUE;

-- R5 : Recherche en collection (TABLE) sur l'ensemble des auteurs d'un livre
-- "Livres écrits par Victor Hugo"
SELECT L.TITRE
FROM LIVRES L, TABLE(L.AUTEURS) A
WHERE A->NOM = 'Hugo' AND A->PRENOM = 'Victor';

-- R6 : Recherche en collection sur les téléphones d'un utilisateur
-- "Utilisateurs ayant le numéro 0235123456"
SELECT U.NOM
FROM UTILISATEURS U
WHERE '0235123456' IN (SELECT * FROM TABLE(U.TELEPHONES));

-- R7 : Héritage de table — chercher dans UTILISATEURS retrouve aussi étudiants et enseignants
-- "Tous les utilisateurs inscrits (toutes catégories)"
SELECT U.NOM, U.PRENOM, U.EMAIL
FROM UTILISATEURS U
ORDER BY U.DATE_INSCRIPTION DESC;

-- R8 : Notation pointée à l'appel de fonction (E..nb_exemplaires_dispo())
-- "Nombre d'exemplaires disponibles par livre"
SELECT L.TITRE, L..NB_EXEMPLAIRES_DISPO()
FROM LIVRES L;

-- R9 : Requête combinant collections et références (cf. exemple "Pont de l'Alma" du cours)
-- "Auteurs des livres actuellement empruntés"
SELECT DISTINCT A->NOM, A->PRENOM
FROM EMPRUNTS E, TABLE(E.EXEMPLAIRE_REF->LIVRE_REF->AUTEURS) A
WHERE E.DATE_RETOUR_REELLE IS NULL;
