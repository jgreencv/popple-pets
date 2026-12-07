"""Hand-picked puppet regions per character view, in reduced (game) pixels of small/<race>_<hero>_<view>.png.
legs: (y_top, (xL0, xL1), (xR0, xR1))  - boxes include x1; rows >= y_top move with the leg
head: polygon, neck pivot                - head + hat/plumes/antennae
arm:  polygon, pivot (elbow/shoulder), hand point   - the prop hand (front views only)
tail: polygon, pivot (root)
hand: weapon grip when there is no arm layer (back views)
chest / hip / shoulder: mount points for sheathed weapons (shoulder = the character's right shoulder)
waist: lean pivot row; hem: row where cloak sway starts
faces: which way the art looks ('r' or 'l'); the composer mirrors so travel direction matches.
"""

SPECS = {
 'sagiri': {
  'boy': {
   'front': dict(faces='r', legs=(92, (19, 28), (29, 39)),
                 head=([(17, 0), (42, 0), (42, 23), (17, 23)], (31, 23)),
                 arm=([(0, 50), (14, 49), (16, 58), (11, 67), (0, 67)], (12, 53), (5, 61)),
                 chest=(30, 38), hip=(36, 58), shoulder=(15, 27), waist=58, hem=66),
   'back': dict(faces='l', legs=(92, (15, 25), (26, 36)),
                head=([(13, 0), (36, 0), (36, 21), (13, 21)], (26, 21)),
                hand=(43, 62), chest=(26, 38), hip=(20, 58), shoulder=(37, 26), waist=58, hem=66)},
  'girl': {
   'front': dict(faces='l', legs=(94, (12, 20), (21, 29)),
                 head=([(6, 0), (52, 0), (52, 42), (45, 42), (40, 27), (6, 27)], (21, 27)),
                 arm=([(0, 45), (16, 45), (17, 57), (0, 59)], (15, 51), (4, 53)),
                 chest=(22, 40), hip=(28, 58), shoulder=(14, 31), waist=56, hem=66),
   'back': dict(faces='r', legs=(93, (10, 19), (20, 29)),
                head=([(4, 0), (48, 0), (48, 42), (41, 42), (37, 22), (4, 22)], (20, 22)),
                hand=(37, 58), chest=(21, 40), hip=(15, 58), shoulder=(31, 30), waist=56, hem=66)}},
 'rillkin': {
  'boy': {
   'front': dict(faces='r', legs=(60, (14, 27), (28, 46)),
                 head=([(16, 0), (41, 0), (41, 19), (16, 19)], (27, 19)),
                 arm=([(11, 23), (21, 23), (23, 39), (11, 39)], (17, 25), (19, 35)),
                 tail=([(0, 45), (11, 45), (17, 51), (15, 60), (13, 70), (0, 70)], (15, 52)),
                 chest=(27, 30), hip=(31, 41), shoulder=(18, 22), waist=40, hem=44),
   'back': dict(faces='l', legs=(62, (4, 17), (20, 36)),
                head=([(9, 0), (31, 0), (31, 17), (9, 17)], (19, 17)),
                tail=([(8, 39), (31, 39), (31, 50), (21, 58), (11, 67), (0, 67), (0, 53), (8, 49)], (20, 42)),
                hand=(34, 35), chest=(19, 28), hip=(26, 40), shoulder=(27, 21), waist=40, hem=44)},
  'girl': {
   'front': dict(faces='l', legs=(60, (3, 12), (13, 24)),
                 head=([(2, 0), (34, 0), (34, 21), (2, 21)], (14, 21)),
                 arm=([(0, 24), (9, 24), (10, 36), (0, 36)], (5, 25), (4, 31)),
                 tail=([(21, 51), (37, 51), (37, 67), (29, 67), (25, 60), (21, 58)], (22, 55)),
                 chest=(14, 30), hip=(18, 42), shoulder=(6, 23), waist=40, hem=44),
   'back': dict(faces='r', legs=(62, (6, 15), (18, 31)),
                head=([(2, 0), (32, 0), (32, 22), (2, 22)], (17, 22)),
                tail=([(8, 41), (23, 41), (23, 50), (13, 60), (6, 68), (0, 68), (0, 57), (8, 50)], (16, 43)),
                hand=(30, 34), chest=(17, 30), hip=(24, 42), shoulder=(26, 24), waist=40, hem=44)}},
 'iwabe': {
  'boy': {
   'front': dict(faces='r', legs=(90, (17, 40), (42, 70)),
                 head=([(24, 0), (62, 0), (62, 24), (24, 24)], (45, 24)),
                 arm=([(8, 44), (26, 44), (28, 60), (28, 77), (11, 77), (8, 60)], (17, 47), (20, 69)),
                 chest=(44, 40), hip=(52, 60), shoulder=(22, 32), waist=56, hem=80),
   'back': dict(faces='l', legs=(90, (4, 24), (30, 52)),
                head=([(14, 0), (46, 0), (46, 20), (14, 20)], (30, 20)),
                hand=(51, 66), chest=(29, 38), hip=(18, 58), shoulder=(42, 30), waist=56, hem=80)},
  'girl': {
   'front': dict(faces='r', legs=(86, (6, 25), (26, 47)),
                 head=([(8, 0), (44, 0), (44, 24), (8, 24)], (24, 24)),
                 arm=([(1, 40), (13, 40), (14, 71), (1, 71)], (8, 43), (8, 64)),
                 chest=(24, 40), hip=(30, 56), shoulder=(10, 36), waist=54, hem=76),
   'back': dict(faces='l', legs=(86, (6, 25), (26, 48)),
                head=([(8, 0), (44, 0), (44, 22), (8, 22)], (25, 22)),
                hand=(45, 62), chest=(25, 40), hip=(18, 56), shoulder=(38, 36), waist=54, hem=76)}},
 'yomayu': {
  'boy': {
   'front': dict(faces='r', legs=(81, (18, 31), (32, 47)),
                 head=([(14, 0), (45, 0), (45, 22), (14, 22)], (30, 22)),
                 arm=([(14, 37), (27, 37), (27, 50), (14, 50)], (21, 39), (21, 46)),
                 chest=(30, 34), hip=(36, 46), shoulder=(20, 25), waist=46, hem=55),
   'back': dict(faces='l', legs=(80, (11, 24), (26, 38)),
                head=([(15, 0), (37, 0), (37, 20), (15, 20)], (26, 20)),
                hand=(44, 50), chest=(26, 34), hip=(18, 46), shoulder=(34, 24), waist=46, hem=55)},
  'girl': {
   'front': dict(faces='l', legs=(81, (16, 24), (25, 32)),
                 head=([(9, 0), (42, 0), (42, 26), (9, 26)], (24, 26)),
                 arm=([(3, 35), (15, 35), (15, 47), (3, 47)], (12, 37), (8, 42)),
                 chest=(25, 36), hip=(30, 46), shoulder=(15, 30), waist=46, hem=55),
   'back': dict(faces='r', legs=(81, (17, 24), (25, 33)),
                head=([(8, 0), (44, 0), (44, 26), (8, 26)], (26, 26)),
                hand=(45, 52), chest=(26, 36), hip=(20, 46), shoulder=(36, 30), waist=46, hem=55)}},
}
