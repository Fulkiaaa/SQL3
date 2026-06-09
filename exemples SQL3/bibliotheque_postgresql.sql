-- =====================================================================
-- SYSTÈME DE BIBLIOTHÈQUE — PostgreSQL (pgAdmin 4)
-- Adaptation objet-relationnel du modèle SQL3
-- À exécuter section par section dans pgAdmin 4 (Query Tool)
-- =====================================================================

-- =====================================================================
-- 0. CRÉATION DE LA BASE (à exécuter une seule fois, hors script)
-- =====================================================================
-- Dans pgAdmin : clic droit sur "Databases" > Create > Database
-- Nom : bibliotheque
-- Puis se connecter à cette base et exécuter la suite.

-- Nettoyage (au cas où on relance le script)
DROP TABLE IF EXISTS emprunts CASCADE;
DROP TABLE IF EXISTS exemplaires CASCADE;
DROP TABLE IF EXISTS livre_auteur CASCADE;
DROP TABLE IF EXISTS livres CASCADE;
DROP TABLE IF EXISTS enseignants CASCADE;
DROP TABLE IF EXISTS etudiants CASCADE;
DROP TABLE IF EXISTS utilisateurs CASCADE;
DROP TABLE IF EXISTS auteurs CASCADE;
DROP TYPE IF EXISTS adresse CASCADE;
DROP TYPE IF EXISTS etat_exemplaire CASCADE;
DROP TYPE IF EXISTS genre_livre CASCADE;

-- =====================================================================
-- 1. TYPES UTILISATEUR
-- =====================================================================

-- 1.1 Type composite ADRESSE (équivalent ADT sans OID)
CREATE TYPE adresse AS (
    rue         VARCHAR(50),
    code_postal INTEGER,
    ville       VARCHAR(30),
    pays        VARCHAR(30)
);

-- 1.2 Type énuméré pour l'état d'un exemplaire
CREATE TYPE etat_exemplaire AS ENUM ('NEUF', 'BON', 'USE', 'ABIME', 'PERDU');

-- 1.3 Type énuméré pour le genre du livre
CREATE TYPE genre_livre AS ENUM ('ROMAN', 'ESSAI', 'BD', 'POESIE', 'SCIENCE', 'JEUNESSE', 'HISTOIRE');

-- =====================================================================
-- 2. TABLES
-- =====================================================================

-- 2.1 Table AUTEURS
CREATE TABLE auteurs (
    id_auteur       SERIAL PRIMARY KEY,
    nom             VARCHAR(50) NOT NULL,
    prenom          VARCHAR(50) NOT NULL,
    nationalite     VARCHAR(50),
    date_naissance  DATE,
    date_deces      DATE
);

-- 2.2 Table UTILISATEURS (table parente)
-- Utilise le type composite ADRESSE et un tableau de téléphones (équivalent SET)
CREATE TABLE utilisateurs (
    id_utilisateur   SERIAL PRIMARY KEY,
    nom              VARCHAR(50) NOT NULL,
    prenom           VARCHAR(50) NOT NULL,
    email            VARCHAR(100) UNIQUE NOT NULL,
    adresse          adresse,
    telephones       VARCHAR(20)[],  -- tableau, équivaut à SET(VARCHAR)
    date_inscription DATE DEFAULT CURRENT_DATE
);

-- 2.3 Sous-table ETUDIANTS (héritage PostgreSQL)
CREATE TABLE etudiants (
    numero_etudiant VARCHAR(20),
    etablissement   VARCHAR(100),
    cycle           VARCHAR(20)
) INHERITS (utilisateurs);

-- 2.4 Sous-table ENSEIGNANTS (héritage PostgreSQL)
CREATE TABLE enseignants (
    discipline      VARCHAR(50),
    etablissement   VARCHAR(100)
) INHERITS (utilisateurs);

-- 2.5 Table LIVRES
CREATE TABLE livres (
    isbn                CHAR(13) PRIMARY KEY,
    titre               VARCHAR(200) NOT NULL,
    annee_publication   INTEGER,
    genre               genre_livre,
    editeur             VARCHAR(100),
    nb_pages            INTEGER
);

-- 2.6 Table de liaison LIVRE_AUTEUR (association many-to-many)
-- Remplace le SET(REF(AUTEUR)) du SQL3
CREATE TABLE livre_auteur (
    isbn        CHAR(13) REFERENCES livres(isbn) ON DELETE CASCADE,
    id_auteur   INTEGER REFERENCES auteurs(id_auteur) ON DELETE CASCADE,
    PRIMARY KEY (isbn, id_auteur)
);

-- 2.7 Table EXEMPLAIRES
CREATE TABLE exemplaires (
    id_exemplaire    SERIAL PRIMARY KEY,
    code_barre       VARCHAR(20) UNIQUE NOT NULL,
    isbn             CHAR(13) NOT NULL REFERENCES livres(isbn),
    etat             etat_exemplaire DEFAULT 'NEUF',
    date_acquisition DATE DEFAULT CURRENT_DATE,
    disponible       BOOLEAN DEFAULT TRUE
);

-- 2.8 Table EMPRUNTS
CREATE TABLE emprunts (
    id_emprunt          SERIAL PRIMARY KEY,
    id_utilisateur      INTEGER NOT NULL,
    id_exemplaire       INTEGER NOT NULL REFERENCES exemplaires(id_exemplaire),
    date_emprunt        DATE NOT NULL DEFAULT CURRENT_DATE,
    date_retour_prevue  DATE NOT NULL,
    date_retour_reelle  DATE
);

-- Index utiles
CREATE INDEX idx_emprunts_utilisateur ON emprunts(id_utilisateur);
CREATE INDEX idx_emprunts_exemplaire  ON emprunts(id_exemplaire);
CREATE INDEX idx_exemplaires_isbn     ON exemplaires(isbn);

-- =====================================================================
-- 3. FONCTIONS (PL/pgSQL)
-- =====================================================================

-- 3.1 Nombre d'exemplaires disponibles pour un livre
CREATE OR REPLACE FUNCTION nb_exemplaires_dispo(p_isbn CHAR(13))
RETURNS INTEGER AS $$
    SELECT COUNT(*)::INTEGER
    FROM exemplaires
    WHERE isbn = p_isbn AND disponible = TRUE;
$$ LANGUAGE SQL;

-- 3.2 Test si un emprunt est en retard
CREATE OR REPLACE FUNCTION est_en_retard(p_id_emprunt INTEGER)
RETURNS BOOLEAN AS $$
    SELECT date_retour_reelle IS NULL
       AND CURRENT_DATE > date_retour_prevue
    FROM emprunts
    WHERE id_emprunt = p_id_emprunt;
$$ LANGUAGE SQL;

-- 3.3 Nombre d'emprunts actifs pour un utilisateur
CREATE OR REPLACE FUNCTION nb_emprunts_actifs(p_id_utilisateur INTEGER)
RETURNS INTEGER AS $$
    SELECT COUNT(*)::INTEGER
    FROM emprunts
    WHERE id_utilisateur = p_id_utilisateur
      AND date_retour_reelle IS NULL;
$$ LANGUAGE SQL;

-- 3.4 Procédure d'emprunt (vérifie la dispo, crée l'emprunt, marque l'exemplaire)
CREATE OR REPLACE PROCEDURE emprunter(
    p_id_utilisateur INTEGER,
    p_id_exemplaire  INTEGER
) AS $$
DECLARE
    v_dispo BOOLEAN;
BEGIN
    SELECT disponible INTO v_dispo
    FROM exemplaires
    WHERE id_exemplaire = p_id_exemplaire;

    IF v_dispo IS NULL THEN
        RAISE EXCEPTION 'Exemplaire % introuvable', p_id_exemplaire;
    END IF;

    IF NOT v_dispo THEN
        RAISE EXCEPTION 'Exemplaire % indisponible', p_id_exemplaire;
    END IF;

    INSERT INTO emprunts (id_utilisateur, id_exemplaire, date_emprunt, date_retour_prevue)
    VALUES (p_id_utilisateur, p_id_exemplaire, CURRENT_DATE, CURRENT_DATE + INTERVAL '21 days');

    UPDATE exemplaires SET disponible = FALSE
    WHERE id_exemplaire = p_id_exemplaire;
END;
$$ LANGUAGE plpgsql;

-- 3.5 Procédure de retour
CREATE OR REPLACE PROCEDURE retourner(p_id_emprunt INTEGER) AS $$
DECLARE
    v_id_exemplaire INTEGER;
BEGIN
    SELECT id_exemplaire INTO v_id_exemplaire
    FROM emprunts
    WHERE id_emprunt = p_id_emprunt;

    IF v_id_exemplaire IS NULL THEN
        RAISE EXCEPTION 'Emprunt % introuvable', p_id_emprunt;
    END IF;

    UPDATE emprunts SET date_retour_reelle = CURRENT_DATE
    WHERE id_emprunt = p_id_emprunt;

    UPDATE exemplaires SET disponible = TRUE
    WHERE id_exemplaire = v_id_exemplaire;
END;
$$ LANGUAGE plpgsql;

-- =====================================================================
-- 4. JEU DE DONNÉES D'EXEMPLE
-- =====================================================================

-- 4.1 Auteurs
INSERT INTO auteurs (nom, prenom, nationalite, date_naissance, date_deces) VALUES
('Hugo',        'Victor',  'Française', '1802-02-26', '1885-05-22'),
('Camus',       'Albert',  'Française', '1913-11-07', '1960-01-04'),
('Tolkien',     'J.R.R.',  'Anglaise',  '1892-01-03', '1973-09-02'),
('Rowling',     'J.K.',    'Anglaise',  '1965-07-31', NULL),
('Ernaux',      'Annie',   'Française', '1940-09-01', NULL),
('Houellebecq', 'Michel',  'Française', '1956-02-26', NULL),
('Le Guin',     'Ursula',  'Américaine','1929-10-21', '2018-01-22'),
('Gaiman',      'Neil',    'Anglaise',  '1960-11-10', NULL);

-- 4.2 Utilisateurs simples
INSERT INTO utilisateurs (nom, prenom, email, adresse, telephones, date_inscription) VALUES
('Martin', 'Sophie', 'sophie.martin@mail.com',
    ROW('12 rue de la Cathédrale', 76000, 'Rouen', 'France')::adresse,
    ARRAY['0612345678'],
    '2024-09-15'),
('Dubois', 'Pierre', 'pierre.dubois@mail.com',
    ROW('5 boulevard des Belges', 76100, 'Rouen', 'France')::adresse,
    ARRAY['0698765432', '0235123456'],
    '2024-10-02'),
('Garcia', 'Maria', 'maria.garcia@mail.com',
    ROW('22 rue Saint-Romain', 76000, 'Rouen', 'France')::adresse,
    ARRAY['0677889900'],
    '2025-02-14');

-- 4.3 Étudiants (sous-table)
INSERT INTO etudiants (nom, prenom, email, adresse, telephones, date_inscription,
                      numero_etudiant, etablissement, cycle) VALUES
('Leroy', 'Fulkia', 'fulkia.leroy@mail.com',
    ROW('3 place du Vieux Marché', 76000, 'Rouen', 'France')::adresse,
    ARRAY['0611223344'],
    '2025-01-10',
    'E2025-0042', 'CMA Normandie', 'Mastère 2'),
('Petit', 'Lucas', 'lucas.petit@univ-rouen.fr',
    ROW('17 rue Beauvoisine', 76000, 'Rouen', 'France')::adresse,
    ARRAY['0623456789'],
    '2024-09-01',
    'E2024-1188', 'Université de Rouen', 'Licence 3');

-- 4.4 Enseignants (sous-table)
INSERT INTO enseignants (nom, prenom, email, adresse, telephones, date_inscription,
                        discipline, etablissement) VALUES
('Bernard', 'Claire', 'claire.bernard@univ-rouen.fr',
    ROW('8 rue Jeanne d''Arc', 76000, 'Rouen', 'France')::adresse,
    ARRAY['0235445566'],
    '2023-09-01',
    'Informatique', 'Université de Rouen'),
('Moreau', 'Thomas', 'thomas.moreau@cma-normandie.fr',
    ROW('45 avenue de Caen', 76100, 'Rouen', 'France')::adresse,
    ARRAY['0235998877'],
    '2022-09-01',
    'Mathématiques', 'CMA Normandie');

-- 4.5 Livres
INSERT INTO livres (isbn, titre, annee_publication, genre, editeur, nb_pages) VALUES
('9782070409228', 'Les Misérables',                 1862, 'ROMAN', 'Gallimard', 1900),
('9782070360024', 'L''Étranger',                    1942, 'ROMAN', 'Gallimard', 186),
('9782266154116', 'Le Seigneur des Anneaux',        1954, 'ROMAN', 'Pocket',    1216),
('9782070643097', 'Les Années',                     2008, 'ESSAI', 'Gallimard', 254),
('9782070612392', 'Harry Potter à l''école',        1997, 'JEUNESSE','Gallimard', 320),
('9782266320474', 'La Main gauche de la nuit',      1969, 'SCIENCE','Pocket',    320),
('9782290024997', 'American Gods',                  2001, 'ROMAN', 'J''ai lu',  624),
('9782253067955', 'La Carte et le Territoire',      2010, 'ROMAN', 'J''ai lu',  448);

-- 4.6 Liens livre-auteur
INSERT INTO livre_auteur (isbn, id_auteur) VALUES
('9782070409228', 1),  -- Hugo / Les Misérables
('9782070360024', 2),  -- Camus / L'Étranger
('9782266154116', 3),  -- Tolkien / SdA
('9782070643097', 5),  -- Ernaux / Les Années
('9782070612392', 4),  -- Rowling / Harry Potter
('9782266320474', 7),  -- Le Guin / Main gauche
('9782290024997', 8),  -- Gaiman / American Gods
('9782253067955', 6);  -- Houellebecq / Carte et Territoire

-- 4.7 Exemplaires (plusieurs par livre)
INSERT INTO exemplaires (code_barre, isbn, etat, date_acquisition, disponible) VALUES
('BIB-001-A', '9782070409228', 'BON',  '2020-03-15', TRUE),
('BIB-001-B', '9782070409228', 'USE',  '2018-06-20', TRUE),
('BIB-002-A', '9782070360024', 'NEUF', '2024-01-10', TRUE),
('BIB-002-B', '9782070360024', 'BON',  '2022-05-12', FALSE),
('BIB-003-A', '9782266154116', 'BON',  '2022-09-05', FALSE),
('BIB-003-B', '9782266154116', 'USE',  '2019-11-30', TRUE),
('BIB-004-A', '9782070643097', 'NEUF', '2024-11-30', TRUE),
('BIB-005-A', '9782070612392', 'BON',  '2023-03-10', TRUE),
('BIB-005-B', '9782070612392', 'ABIME','2019-08-22', TRUE),
('BIB-006-A', '9782266320474', 'NEUF', '2025-01-15', TRUE),
('BIB-007-A', '9782290024997', 'BON',  '2024-06-01', FALSE),
('BIB-008-A', '9782253067955', 'BON',  '2023-09-18', TRUE);

-- 4.8 Emprunts
-- Note : id_utilisateur référence l'ID dans utilisateurs OU sous-tables
INSERT INTO emprunts (id_utilisateur, id_exemplaire, date_emprunt, date_retour_prevue, date_retour_reelle) VALUES
(4, 5,  '2026-04-20', '2026-05-11', NULL),         -- Fulkia (étudiante) emprunte SdA, en cours
(1, 1,  '2026-03-15', '2026-04-05', '2026-04-03'), -- Sophie a retourné Les Misérables à temps
(2, 3,  '2026-02-01', '2026-02-22', '2026-03-10'), -- Pierre a retourné L'Étranger en retard
(6, 11, '2026-05-01', '2026-05-22', NULL),         -- Claire (enseignante) emprunte American Gods, en cours
(3, 4,  '2026-04-10', '2026-05-01', NULL),         -- Maria emprunte L'Étranger, en cours (en retard à la date du 18 mai)
(5, 8,  '2026-05-05', '2026-05-26', NULL);         -- Lucas (étudiant) emprunte Harry Potter, en cours

-- =====================================================================
-- 5. EXEMPLES DE REQUÊTES À TESTER
-- =====================================================================

-- R1 : Accès à un attribut composite (équivalent notation .. du SQL3)
-- "Utilisateurs habitant Rouen"
SELECT nom, prenom, (adresse).ville
FROM utilisateurs
WHERE (adresse).ville = 'Rouen';

-- R2 : Jointure pour atteindre l'utilisateur depuis un emprunt
-- (équivalent du parcours -> du SQL3)
-- "Qui a actuellement un emprunt en cours ?"
SELECT u.nom, u.prenom, e.date_emprunt
FROM emprunts e
JOIN utilisateurs u ON u.id_utilisateur = e.id_utilisateur
WHERE e.date_retour_reelle IS NULL;

-- R3 : Triple jointure (emprunt -> exemplaire -> livre)
-- "Titres des livres actuellement empruntés"
SELECT l.titre, u.nom AS emprunteur
FROM emprunts e
JOIN exemplaires ex ON ex.id_exemplaire = e.id_exemplaire
JOIN livres l       ON l.isbn = ex.isbn
JOIN utilisateurs u ON u.id_utilisateur = e.id_utilisateur
WHERE e.date_retour_reelle IS NULL;

-- R4 : Appel de fonction
-- "Emprunts actuellement en retard"
SELECT e.id_emprunt, u.nom, u.prenom, e.date_retour_prevue,
       CURRENT_DATE - e.date_retour_prevue AS jours_retard
FROM emprunts e
JOIN utilisateurs u ON u.id_utilisateur = e.id_utilisateur
WHERE est_en_retard(e.id_emprunt) = TRUE;

-- R5 : Livres écrits par un auteur donné
-- "Livres écrits par Victor Hugo"
SELECT l.titre, l.annee_publication
FROM livres l
JOIN livre_auteur la ON la.isbn = l.isbn
JOIN auteurs a       ON a.id_auteur = la.id_auteur
WHERE a.nom = 'Hugo' AND a.prenom = 'Victor';

-- R6 : Recherche dans un tableau (équivalent recherche en collection SET)
-- "Utilisateurs ayant le numéro 0235123456"
SELECT nom, prenom, telephones
FROM utilisateurs
WHERE '0235123456' = ANY(telephones);

-- R7 : Héritage de table — UTILISATEURS inclut étudiants et enseignants
-- "Tous les utilisateurs inscrits (toutes catégories)"
SELECT nom, prenom, email, date_inscription
FROM utilisateurs
ORDER BY date_inscription DESC;

-- R7-bis : Seulement les utilisateurs "simples" (ni étudiant ni enseignant)
SELECT nom, prenom, email
FROM ONLY utilisateurs;

-- R8 : Disponibilité par livre
-- "Nombre d'exemplaires disponibles par livre"
SELECT l.titre, nb_exemplaires_dispo(l.isbn) AS dispos
FROM livres l
ORDER BY dispos DESC;

-- R9 : Combinaison collections + références
-- "Auteurs des livres actuellement empruntés"
SELECT DISTINCT a.nom, a.prenom
FROM emprunts e
JOIN exemplaires ex   ON ex.id_exemplaire = e.id_exemplaire
JOIN livre_auteur la  ON la.isbn = ex.isbn
JOIN auteurs a        ON a.id_auteur = la.id_auteur
WHERE e.date_retour_reelle IS NULL;

-- R10 : Test des procédures
-- Emprunter l'exemplaire 6 (BIB-003-B) par l'utilisateur 1 (Sophie)
-- CALL emprunter(1, 6);

-- Retourner l'emprunt 1 (Fulkia rapporte SdA)
-- CALL retourner(1);
