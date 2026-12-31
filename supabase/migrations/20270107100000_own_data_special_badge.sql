-- A thirteenth badge, outside "Pemula", "Pertengahan" and "Legend": 1,000
-- approved reviews. It has one goal instead of three.
begin;

alter table own_data_private.badge_goals drop constraint badge_goals_goals_check;
alter table own_data_private.badge_goals add constraint badge_goals_goals_check check (
  goals[1]>0 and (cardinality(goals)=1 or (cardinality(goals)=3 and goals[1]<goals[2] and goals[2]<goals[3])));
insert into own_data_private.badge_goals(badge,place,goals) values ('sifuSeribu',13,'{1000}');

commit;
