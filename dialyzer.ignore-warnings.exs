# Dialyzer ignore list — known existing violations.
#
# CI gates NEW violations: remove an entry when you fix the underlying code
# (then `mix dialyzer` must pass without it).
#
# Generated with: mix dialyzer --format ignore_file_strict
# Entries are {file, warning_description} tuples (line-independent).

[
  {"lib/mix/tasks/voile.gen_token.ex",
   "Callback info about the Mix.Task behaviour is not available."},
  {"lib/mix/tasks/voile.gen_token.ex", "Function Mix.Task.run/1 does not exist."},
  {"lib/mix/tasks/voile.migrate.ex",
   "Callback info about the Mix.Task behaviour is not available."},
  {"lib/mix/tasks/voile.migrate.ex", "Function Mix.Task.run/1 does not exist."},
  {"lib/mix/tasks/voile.update.ex",
   "Callback info about the Mix.Task behaviour is not available."},
  {"lib/mix/tasks/voile.update.ex", "Function Mix.Task.run/2 does not exist."},
  {"lib/voile/clearance.ex", "The function call slice will not succeed."},
  {"lib/voile/clearance.ex", "Function parse_node_prefix/1 will never be called."},
  {"lib/voile/clearance.ex", "Function get_unpad_node_name/1 will never be called."},
  {"lib/voile/clearance.ex", "The function call getenv will not succeed."},
  {"lib/voile/schema/stock_opname.ex", "The pattern can never match the type :ok."},
  {"lib/voile/schema/stock_opname.ex", "The pattern can never match the type {number(), :ok}."},
  {"lib/voile/schema/stock_opname.ex",
   "The pattern can never match the type {non_neg_integer(), :ok}."},
  {"lib/voile/utils/collection_logger.ex",
   "The pattern can never match the type \n  {byte(), byte(), byte(), byte()}\n  | {char(), char(), char(), char(), char(), char(), char(), char()}\n."},
  {"lib/voile/utils/collection_logger.ex",
   "The pattern variable _remote_ip@1 can never match the type, because it is covered by previous clauses."},
  {"lib/voile/utils/collection_logger.ex",
   "The pattern variable _ can never match the type, because it is covered by previous clauses."},
  {"lib/voile_web/components/core_components.ex", "The pattern can never match the type true."},
  {"lib/voile_web/live/dashboard/catalog/collection_live/import_export.ex",
   "The guard clause can never succeed."},
  {"lib/voile_web/live/dashboard/glam/library/ledger/transact.ex",
   "The guard clause can never succeed."},
  {"lib/voile_web/live/dashboard/members/clearance/settings.ex",
   "The pattern variable _ can never match the type, because it is covered by previous clauses."},
  {"lib/voile_web/live/dashboard/members/clearance/settings.ex",
   "The function call to_base64 will not succeed."},
  {"lib/voile_web/controllers/frontend/clearance_qr_controller.ex",
   "The function call render will not succeed."},
  {"lib/voile_web/live/dashboard/catalog/collection_live/form_collection_helper.ex",
   "The function call byte_size will not succeed."}
]
