-- =====================================================================
-- SYSTÈME DE GESTION D'UN PARC DE VÉHICULES INTELLIGENTS
-- Syntaxe conforme au cours "L'objet-relationnel et SQL3"
-- =====================================================================


-- =====================================================================
-- PARTIE 1 : MODÉLISATION ET TYPES ABSTRAITS
-- =====================================================================

-- 1.1 Type t_adresse (valeur simple, sans OID)
CREATE TYPE T_ADRESSE WITHOUT OID (
    RUE         VARCHAR,
    VILLE       VARCHAR,
    CODE_POSTAL VARCHAR
);

-- 1.2 Type t_personne (avec OID pour pouvoir être référencée)
--     NOT FINAL implicite grâce à l'héritage déclaré plus bas
CREATE TYPE T_PERSONNE WITH OID VISIBLE (
    NOM             VARCHAR,
    PRENOM          VARCHAR,
    DATE_NAISSANCE  DATE,
    ADRESSE         T_ADRESSE,

    -- Renvoie "Nom Prénom"
    FUNCTION IDENTITE(P T_PERSONNE) RETURNS (VARCHAR)
    { RETURN P.NOM || ' ' || P.PRENOM }
    END FUNCTION,

    -- Renvoie l'âge en années
    FUNCTION CALCUL_AGE(P T_PERSONNE) RETURNS (INT)
    { RETURN FLOOR((CURRENT_DATE - P.DATE_NAISSANCE) / 365.25) }
    END FUNCTION
);

-- 1.3 Héritage : t_conducteur hérite de t_personne
CREATE TYPE T_CONDUCTEUR UNDER T_PERSONNE (
    NUMERO_PERMIS   VARCHAR,
    DATE_VISITE_MED DATE,

    -- Redéfinition de IDENTITE pour afficher le permis
    FUNCTION IDENTITE(C T_CONDUCTEUR) RETURNS (VARCHAR)
    { RETURN 'Conducteur : ' || C.NOM || ' ' || C.PRENOM
             || ' (Permis : ' || C.NUMERO_PERMIS || ')' }
    END FUNCTION,

    -- Retourne TRUE si la visite médicale date de plus de 5 ans
    FUNCTION EST_PRIORITAIRE(C T_CONDUCTEUR) RETURNS (BOOLEAN)
    { RETURN ((CURRENT_DATE - C.DATE_VISITE_MED) / 365.25 >= 5) }
    END FUNCTION
);


-- =====================================================================
-- PARTIE 2 : COLLECTIONS ET IMBRICATIONS
-- =====================================================================

-- 2.1 Type collection pour l'historique d'entretien
--     (ensemble de chaînes, viole volontairement la 1NF)
CREATE TYPE T_HISTORIQUE_ENTRETIEN (SET(VARCHAR));


-- =====================================================================
-- PARTIE 3 : RÉFÉRENCES ET NAVIGATION
-- =====================================================================

-- 3.1 Type t_vehicule : REF vers propriétaire + collection d'entretiens
CREATE TYPE T_VEHICULE WITH OID VISIBLE (
    IMMATRICULATION VARCHAR,
    MARQUE          VARCHAR,
    MODELE          VARCHAR,
    COULEUR         VARCHAR,
    ANNEE           INT,
    PROPRIETAIRE    REF(T_PERSONNE),          -- navigation par OID
    ENTRETIENS      T_HISTORIQUE_ENTRETIEN    -- collection imbriquée
);


-- 3.2 Tables physiques (OF <type>)
CREATE TABLE TAB_PERSONNES    OF T_PERSONNE;

-- Sous-table héritée : les conducteurs sont des personnes
CREATE TABLE TAB_CONDUCTEURS  UNDER TAB_PERSONNES
    WITH (NUMERO_PERMIS VARCHAR, DATE_VISITE_MED DATE);

CREATE TABLE TAB_VEHICULES    OF T_VEHICULE;


-- 3.3 Jeu de données cohérent

-- Personnes simples
INSERT INTO TAB_PERSONNES VALUES (
    'Martin', 'Alice', DATE '1985-03-15',
    T_ADRESSE('12 rue des Lilas', 'Paris', '75011')
);

INSERT INTO TAB_PERSONNES VALUES (
    'Dupont', 'Jean', DATE '1990-07-22',
    T_ADRESSE('8 avenue Foch', 'Lyon', '69006')
);

-- Conducteurs (sous-table)
INSERT INTO TAB_CONDUCTEURS VALUES (
    'Bernard', 'Sophie', DATE '1978-11-05',
    T_ADRESSE('3 rue du Moulin', 'Rouen', '76000'),
    'AB-123-CD', DATE '2018-06-01'   -- visite > 5 ans → prioritaire
);

INSERT INTO TAB_CONDUCTEURS VALUES (
    'Lemaire', 'Paul', DATE '1995-04-12',
    T_ADRESSE('7 rue Victor Hugo', 'Caen', '14000'),
    'EF-456-GH', DATE '2024-01-15'   -- visite récente → non prioritaire
);

-- Véhicules (avec REF et collection d'entretiens)
INSERT INTO TAB_VEHICULES VALUES (
    'AA-123-BB', 'Renault', 'Clio', 'Rouge', 2019,
    (SELECT REF(P) FROM TAB_PERSONNES P WHERE P.NOM = 'Martin'),
    SET('Vidange - 15/01/2023',
        'Freins - 10/06/2023',
        'CT - 20/09/2024')
);

INSERT INTO TAB_VEHICULES VALUES (
    'CC-456-DD', 'Peugeot', '308', 'Bleu', 2021,
    (SELECT REF(P) FROM TAB_PERSONNES P WHERE P.NOM = 'Dupont'),
    SET('Révision - 03/03/2024')
);

INSERT INTO TAB_VEHICULES VALUES (
    'EE-789-FF', 'Citroën', 'C3', 'Rouge', 2017,
    (SELECT REF(C) FROM TAB_CONDUCTEURS C WHERE C.NOM = 'Bernard'),
    SET('Vidange - 01/04/2022',
        'Courroie - 15/11/2023')
);

INSERT INTO TAB_VEHICULES VALUES (
    'GG-321-HH', 'Toyota', 'Yaris', 'Noir', 2022,
    (SELECT REF(C) FROM TAB_CONDUCTEURS C WHERE C.NOM = 'Lemaire'),
    SET('Première révision - 10/05/2023')
);


-- =====================================================================
-- PARTIE 4 : REQUÊTES AVANCÉES ET PL/SQL
-- =====================================================================

-- 4.1 Navigation par REF — Propriétaires de voitures rouges (sans JOIN)
--     Notation -> pour parcourir la référence depuis TAB_VEHICULES
SELECT V.PROPRIETAIRE->NOM    AS NOM,
       V.PROPRIETAIRE->PRENOM AS PRENOM
FROM   TAB_VEHICULES V
WHERE  V.COULEUR = 'Rouge';

-- Double parcours pour récupérer l'adresse du propriétaire
SELECT V.IMMATRICULATION,
       V.PROPRIETAIRE->NOM          AS NOM,
       V.PROPRIETAIRE->ADRESSE..VILLE AS VILLE
FROM   TAB_VEHICULES V
WHERE  V.COULEUR = 'Rouge';


-- 4.2 Procédure PL/SQL (SQL/PSM) — conducteurs à renouveler leur visite médicale
CREATE PROCEDURE LISTER_CONDUCTEURS_PRIORITAIRES ()
{
    DECLARE V_NOM       VARCHAR;
    DECLARE V_PRENOM    VARCHAR;
    DECLARE V_PERMIS    VARCHAR;
    DECLARE V_IMMAT     VARCHAR;

    FOR EACH ROW (V_IMMAT, V_PROPRIETAIRE_REF) IN
        (SELECT V.IMMATRICULATION, V.PROPRIETAIRE
         FROM   TAB_VEHICULES V)
    DO
        -- Tester si le propriétaire est un conducteur (sous-type)
        IF V_PROPRIETAIRE_REF IS OF TYPE T_CONDUCTEUR THEN
            -- Appel de la méthode EST_PRIORITAIRE via notation pointée
            IF EST_PRIORITAIRE(CAST(V_PROPRIETAIRE_REF AS T_CONDUCTEUR)) = TRUE THEN
                SET V_NOM    = V_PROPRIETAIRE_REF->NOM;
                SET V_PRENOM = V_PROPRIETAIRE_REF->PRENOM;
                SET V_PERMIS = CAST(V_PROPRIETAIRE_REF AS T_CONDUCTEUR).NUMERO_PERMIS;
                -- Affichage du résultat
                PRINT 'Véhicule : ' || V_IMMAT
                   || ' | ' || IDENTITE(CAST(V_PROPRIETAIRE_REF AS T_CONDUCTEUR))
                   || ' | Permis : ' || V_PERMIS;
            END IF;
        END IF;
    END FOR;
}
END PROCEDURE;

-- Appel
CALL LISTER_CONDUCTEURS_PRIORITAIRES();