# prohibited_items (admin web)

Route `/prohibited-items`. What cannot be listed, in groups. A title that contains one of a group's words cannot be
published (`PROHIBITED_ITEM`, enforced by a database trigger). A group can also name phrases that are fine ("toy pistol").

- Add, edit, or switch a group off; nothing is deleted. A change applies at once, is audited (`save_prohibited_item`), and
  makes the list a draft again.
- The first list is a draft written for this project. **Settings > Prohibited items list approved** records that Sapati and a
  lawyer agreed to it. Until then the app calls it a draft, and Release checks warns.
- Published listings that match a new word stay public. The page shows them.
- Data: `ProhibitedItemsRepository`.
