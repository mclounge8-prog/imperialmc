DELETE FROM Товары
WHERE КодТовара NOT IN (SELECT КодТовара FROM Строки_прихода)
  AND КодТовара NOT IN (SELECT КодТовара FROM Строки_расхода);
