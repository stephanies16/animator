.read movies.sql
-- Lab 10: SQL
-- The line above creates the titles table used in Questions 3 and 4 (don't change it)

-- Pizza places and their opening and closing hours (don't change this table)
CREATE TABLE pizzas (name TEXT, open INTEGER, close INTEGER);

INSERT INTO pizzas VALUES
  ("Artichoke", 12, 15),
  ("La Val's", 11, 22),
  ("Sliver", 11, 20),
  ("Cheeseboard", 16, 23),
  ("Emilia's", 13, 18);


-- Q1: Pizza places that open before 13 o'clock, in reverse alphabetical order
CREATE TABLE opening AS
  SELECT "REPLACE THIS LINE WITH YOUR SOLUTION";


-- Q2: How long you could study at each pizza place that opens before 14 o'clock
CREATE TABLE study AS
  SELECT "REPLACE THIS LINE WITH YOUR SOLUTION";


-- Q3: The 10 newest movies
CREATE TABLE newest AS
  SELECT "REPLACE THIS LINE WITH YOUR SOLUTION";


-- Q4: Movies since 2000 that run over 3 hours, and how far over
CREATE TABLE long_movies AS
  SELECT "REPLACE THIS LINE WITH YOUR SOLUTION";
