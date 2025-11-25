

-- Question 1: Create Tables

CREATE TABLE Customers (
    first_name VARCHAR(20),
    last_name VARCHAR(20),
    birthday DATE,
    c_id INT PRIMARY KEY
);

CREATE TABLE Employees (
    first_name VARCHAR(20),
    last_name VARCHAR(20),
    birthday DATE,
    e_id INT PRIMARY KEY
);

CREATE TABLE Deals (
    value INT,
    d_id INT PRIMARY KEY
);

CREATE TABLE TypesInDeals (
    d_id INT,
    type VARCHAR(20) PRIMARY KEY,
    FOREIGN KEY (d_id) REFERENCES Deals(d_id)
);

CREATE TABLE Stock (
    amount INT,
    type VARCHAR(20),
    name VARCHAR(20) PRIMARY KEY,
    FOREIGN KEY (type) REFERENCES TypesInDeals(type)
);

CREATE TABLE Transactions (
    date DATE,
    challenge BOOL,
    c_id INT,
    e_id INT,
    t_id INT PRIMARY KEY,
    FOREIGN KEY (c_id) REFERENCES Customers(c_id),
    FOREIGN KEY (e_id) REFERENCES Employees(e_id)
);

CREATE TABLE ItemsInTransactions (
    name VARCHAR(20),
    cost INT,
    t_id INT,
    FOREIGN KEY (name) REFERENCES Stock(name),
    FOREIGN KEY (t_id) REFERENCES Transactions(t_id)
);


-- Question 2: Insert Data

INSERT INTO Customers (first_name, last_name, c_id, birthday) 
VALUES ('Ben', 'Thompson', 6, '1992-07-21');

INSERT INTO Employees (first_name, last_name, e_id, birthday) 
VALUES ('Rita', 'Davies', 5, '2000-10-07');

INSERT INTO Transactions (date, challenge, c_id, e_id, t_id) 
VALUES ('2025-09-07', 0, 6, 5, 18);

INSERT INTO Stock (amount, type, name) 
VALUES (7, NULL, 'Newspaper'), (4, NULL, 'Pen');

INSERT INTO ItemsInTransactions (name, cost, t_id) 
VALUES ('Newspaper', 149, 18), ('Pen', 99, 18);

-- Question 3: August 2025 Sales by David

CREATE VIEW August2025SalesByDavid AS
SELECT COUNT(*) AS number_of_sales
FROM Transactions
WHERE e_id = 4
AND date >= '2025-08-01'
AND date < '2025-09-01';

-- Question 4: Above 25 Check for Alcohol Purchases

CREATE VIEW Above25 AS
SELECT DISTINCT t.t_id, t.challenge,
    CASE 
        WHEN DATEDIFF(t.date, c.birthday) >= 9132 THEN 1
        ELSE 0
    END AS above_25
FROM Transactions t
JOIN Customers c ON t.c_id = c.c_id
JOIN ItemsInTransactions iit ON t.t_id = iit.t_id
JOIN Stock s ON iit.name = s.name
WHERE s.type = 'Alcohol';

-- Question 5: Stock Left After Sales

CREATE VIEW ItemsSold AS
SELECT name, COUNT(*) AS sold
FROM ItemsInTransactions
GROUP BY name;

CREATE VIEW StockLeft AS
SELECT s.name, s.amount - COALESCE(sold.sold, 0) AS stock_left
FROM Stock s
LEFT JOIN ItemsSold sold ON s.name = sold.name;

-- Question 6: Prize Draw

CREATE VIEW August2025Transactions AS
SELECT c_id, COUNT(*) AS number_of_transactions
FROM Transactions
WHERE date >= '2025-08-01' AND date < '2025-09-01'
GROUP BY c_id;

CREATE VIEW CustomerEmployeeMatch AS
SELECT c.c_id,
    CASE 
        WHEN EXISTS (
            SELECT 1 FROM Employees e 
            WHERE e.first_name = c.first_name 
            AND e.last_name = c.last_name 
            AND e.birthday = c.birthday
        ) THEN 1
        ELSE 0
    END AS is_employee
FROM Customers c;

CREATE VIEW PrizeDraw AS
SELECT a.c_id, a.number_of_transactions, cem.is_employee
FROM August2025Transactions a
JOIN CustomerEmployeeMatch cem ON a.c_id = cem.c_id
ORDER BY cem.is_employee, a.number_of_transactions, a.c_id;

-- Question 7: Numbered Items In Transactions
-- For each transaction, type, and item name, count how many items of that type
-- in the same transaction are at least as cheap as this item

CREATE VIEW ItemsWithType AS
SELECT iit.t_id, iit.name, iit.cost, s.type
FROM ItemsInTransactions iit
JOIN Stock s ON iit.name = s.name;

CREATE VIEW NumberedItemsInTransactions AS
SELECT iwt1.t_id, iwt1.type, iwt1.name,
    COUNT(*) AS cheapest
FROM ItemsWithType iwt1
JOIN ItemsWithType iwt2
    ON iwt1.t_id = iwt2.t_id
    AND iwt1.type = iwt2.type
    AND iwt2.cost <= iwt1.cost
WHERE iwt1.type IS NOT NULL
GROUP BY iwt1.t_id, iwt1.type, iwt1.name, iwt1.cost;

-- Question 8: Cost of Transactions
-- Calculates the total cost per transaction considering deals, leftover items, and null-type items.

-- Step 1: Count how many items of each type appear in each transaction (ignore NULL types)
CREATE VIEW TypeCountInTransaction AS
SELECT t_id, type, COUNT(*) AS count
FROM ItemsWithType
WHERE type IS NOT NULL
GROUP BY t_id, type;

-- Step 2: Ensure every transaction has an entry for every possible type (fill with zeros)
CREATE VIEW AllTransactionTypesCombos AS
SELECT DISTINCT t.t_id, tid.type
FROM Transactions t
CROSS JOIN TypesInDeals tid;

CREATE VIEW TypeCountWithZeros AS
SELECT atc.t_id, atc.type, COALESCE(MAX(tct.count), 0) AS count
FROM AllTransactionTypesCombos atc
LEFT JOIN TypeCountInTransaction tct
    ON atc.t_id = tct.t_id AND atc.type = tct.type
GROUP BY atc.t_id, atc.type;

-- Step 3: For each transaction and each deal, find how many full deals can be formed
CREATE VIEW DealsPerTransaction AS
SELECT
    tcz.t_id,
    d.d_id,
    d.value,
    MIN(tcz.count) AS deals_count
FROM TypeCountWithZeros tcz
JOIN TypesInDeals tid ON tcz.type = tid.type
JOIN Deals d ON tid.d_id = d.d_id
GROUP BY tcz.t_id, d.d_id, d.value;

-- Step 4: Expand deal counts to each type that makes up the deal
CREATE VIEW DealsCountByType AS
SELECT
    dpt.t_id,
    tid.type,
    dpt.deals_count
FROM DealsPerTransaction dpt
JOIN TypesInDeals tid ON dpt.d_id = tid.d_id;

-- Step 5: Subtract items used in deals from total items to get leftover items
CREATE VIEW ItemsLeftAfterDeals AS
SELECT
    tcz.t_id,
    tcz.type,
    tcz.count - COALESCE(dcbt.deals_count, 0) AS items_left
FROM TypeCountWithZeros tcz
LEFT JOIN DealsCountByType dcbt
    ON tcz.t_id = dcbt.t_id
   AND tcz.type = dcbt.type;

-- Step 6: Helper view with cost included (separate from Question 7's view)
CREATE VIEW NumberedItemsWithCost AS
SELECT
    iwt1.t_id,
    iwt1.type,
    iwt1.name,
    iwt1.cost,
    COUNT(*) AS cheapest
FROM ItemsWithType iwt1
JOIN ItemsWithType iwt2
    ON iwt1.t_id = iwt2.t_id
   AND iwt1.type = iwt2.type
   AND iwt2.cost <= iwt1.cost
WHERE iwt1.type IS NOT NULL
GROUP BY iwt1.t_id, iwt1.type, iwt1.name, iwt1.cost;

-- Step 7: Calculate the cost of remaining (non-deal) items
CREATE VIEW CostOfRemainingItems AS
SELECT
    ilad.t_id,
    COALESCE(SUM(nit.cost), 0) AS remaining_cost
FROM ItemsLeftAfterDeals ilad
LEFT JOIN NumberedItemsWithCost nit
    ON ilad.t_id = nit.t_id
   AND ilad.type = nit.type
   AND nit.cheapest <= ilad.items_left
GROUP BY ilad.t_id;

-- Step 8: Calculate cost of items whose type is NULL (not part of any deal)
CREATE VIEW CostOfNullItems AS
SELECT
    i.t_id,
    COALESCE(SUM(i.cost), 0) AS null_cost
FROM ItemsWithType i
WHERE i.type IS NULL
GROUP BY i.t_id;

-- Step 9: Calculate total cost contributed by deals (deal value * number of deals)
CREATE VIEW CostOfDeals AS
SELECT
    dpt.t_id,
    COALESCE(SUM(d.value * dpt.deals_count), 0) AS deals_cost
FROM DealsPerTransaction dpt
JOIN Deals d ON dpt.d_id = d.d_id
GROUP BY dpt.t_id;

-- Step 10: Combine everything for final transaction cost
CREATE VIEW CostOfTransactions AS
SELECT
    t.t_id,
    COALESCE(cri.remaining_cost, 0)
  + COALESCE(cni.null_cost, 0)
  + COALESCE(cod.deals_cost, 0) AS cost
FROM Transactions t
LEFT JOIN CostOfRemainingItems cri ON t.t_id = cri.t_id
LEFT JOIN CostOfNullItems cni       ON t.t_id = cni.t_id
LEFT JOIN CostOfDeals cod           ON t.t_id = cod.t_id;

INSERT INTO Customers (first_name, last_name, birthday, c_id) VALUES
('Alice', 'Brown', '2001-03-15', 1),
('Ben', 'Thompson', '1992-07-21', 2),
('Clara', 'Nguyen', '2000-08-22', 3),
('David', 'Smith', '1999-05-30', 4),
('Ella', 'Martinez', '1978-12-10', 5);

INSERT INTO Employees (first_name, last_name, birthday, e_id) VALUES
('Clara', 'Nguyen', '2000-08-22', 1),
('Alice', 'Brown', '1990-02-11', 2),
('William', 'Johnson', '2001-03-15', 3),
('David', 'Smith', '1999-05-30', 4);

INSERT INTO Deals (value,d_id) VALUES
(700,1),
(300,2);

INSERT INTO TypesInDeals(d_id, type) VALUES
(1,'Main'),
(1,'Alcohol'),
(1,'Side dish'),
(2,'Drink'),
(2,'Lunch'),
(2,'Sweet');

INSERT INTO Stock (amount,type,name) VALUES
(5,'Drink','Milk'),
(12,null,'Eggs'),
(4,'Drink','Soda'),
(3,null,'Butter'),
(4,'Lunch','Sandwich'),
(4,'Main','Chicken breast'),
(8,'Sweet','Apple'),
(15,'Sweet','Banana'),
(4,'Drink','Orange juice'),
(8,'Side dish','Spaghetti'),
(12,'Drink','Coffee'),
(9,'Drink','Tea'),
(3,null,'Cereal'),
(3,'Side dish','Fried rice'),
(7,'Main','Steak'),
(3,null,'Toilet paper'),
(4,null,'Soap'),
(20,'Alcohol','Beer'),
(8,'Alcohol','Wine'),
(7,'Lunch','Pasta salad'),
(3,'Lunch','Sushi'),
(5,'Main','Pizza'),
(11,'Main','Pie'),
(6,'Side dish','Potato'),
(9,'Sweet','Chocolate');

INSERT INTO Transactions (date,challenge,c_id, e_id, t_id) VALUES
('2024-08-12',0,5,4,1),
('2024-07-01',1,1,4,2),
('2025-07-24',0,3,4,3),
('2025-07-24',0,2,1,4),
('2025-07-31',0,1,4,5),
('2025-08-01',1,1,2,6),
('2025-08-06',0,1,4,7),
('2025-08-11',0,2,4,8),
('2025-08-12',1,3,2,9),
('2025-08-14',0,3,4,10),
('2025-08-14',1,3,4,11),
('2025-08-19',1,2,2,12),
('2025-08-19',0,4,3,13),
('2025-08-22',0,1,1,14),
('2025-08-27',1,3,4,15),
('2025-08-30',0,2,4,16),
('2025-09-01',1,1,4,17);


INSERT INTO ItemsInTransactions (name, cost, t_id) VALUES
-- Transaction 1
('Milk', 120, 1),
('Eggs', 250, 1),
('Butter', 230, 1),

-- Transaction 2
('Chicken breast', 540, 2),
('Spaghetti', 150, 2),
('Wine',500,2),

-- Transaction 3
('Sandwich', 350, 3),
('Pasta salad', 400, 3),
('Chocolate', 120, 3),
('Banana',100,3),
('Apple',140,3),
('Soda', 100, 3),
('Orange juice',240,3),
('Coffee',480,3),
('Tea',300,3),

-- Transaction 4
('Chicken breast', 540, 4),
('Steak', 600, 4),
('Spaghetti', 150, 4),

-- Transaction 5
('Tea', 200, 5),
('Pie', 450, 5),
('Apple', 80, 5),

-- Transaction 6
('Beer', 300, 6),
('Wine', 500, 6),
('Steak', 790, 6),
('Potato', 250, 6),
('Toilet paper', 380, 6),

-- Transaction 7
('Wine', 850, 7),
('Pasta salad', 520, 7),

-- Transaction 8
('Pizza', 600, 8),
('Soda', 100, 8),
('Chocolate', 120, 8),

-- Transaction 9
('Beer', 300, 9),
('Wine', 500, 9),
('Steak', 790, 9),
('Toilet paper', 380, 9),

-- Transaction 10
('Soap', 100, 10),
('Toilet paper', 380, 10),

-- Transaction 11
('Beer', 300, 11),
('Sandwich', 350, 11),

-- Transaction 12
('Fried rice', 450, 12),
('Chicken breast', 540, 12),
('Wine',800,12),
('Beer',300,12),
('Tea', 200, 12),
('Pasta salad',400,12),
('Apple',120,12),

-- Transaction 13
('Milk', 120, 13),
('Cereal', 340, 13),
('Banana', 110, 13),

-- Transaction 14
('Sushi', 620, 14),
('Wine', 850, 14),

-- Transaction 15
('Apple', 80, 15),
('Beer',300, 15),
('Coffee', 480, 15),

-- Transaction 16
('Pasta salad', 520, 16),
('Beer', 300, 16),

-- Transaction 17
('Steak', 790, 17),
('Potato', 250, 17),
('Wine', 850, 17);
