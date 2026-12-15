defmodule Voile.Utils.CsvFormulaGuard do
  @moduledoc """
  Neutralizes CSV formula injection (SEC-20): exported cells whose value
  begins with `=`, `+`, `-`, `@`, TAB or CR are interpreted as formulas by
  spreadsheet applications (Excel, LibreOffice, Google Sheets). Since exported
  values include member- and visitor-supplied text, dangerous leading
  characters are prefixed with a single quote so the cell stays a literal
  string.
  """

  @dangerous_prefixes ["=", "+", "-", "@", "\t", "\r"]

  @spec defuse(term()) :: String.t()
  def defuse(value) when is_binary(value) do
    if value != "" and String.at(value, 0) in @dangerous_prefixes do
      "'" <> value
    else
      value
    end
  end

  def defuse(value), do: to_string(value)

  @doc """
  Defuses every cell of a CSV row (a list of values).
  """
  def defuse_row(row) when is_list(row), do: Enum.map(row, &defuse/1)
end
