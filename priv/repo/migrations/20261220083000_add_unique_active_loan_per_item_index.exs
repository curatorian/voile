defmodule Voile.Repo.Migrations.AddUniqueActiveLoanPerItemIndex do
  use Ecto.Migration

  def change do
    # Guarantees at most one "still out" transaction per item — backstop for
    # concurrent checkouts of the same item. Loans stay 'active' until they
    # come back; 'overdue', 'lost' and 'damaged' also mean the item is still out.
    # This index will fail to build if the table already contains duplicates,
    # so dedupe any legacy active-loan rows first (via a data-fix migration or
    # manually) before running it.
    create index(:lib_transactions, [:item_id],
             name: :lib_transactions_one_active_loan_per_item_idx,
             unique: true,
             where: "status IN ('active', 'overdue', 'lost', 'damaged')"
           )
  end
end
