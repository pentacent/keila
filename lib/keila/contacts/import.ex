NimbleCSV.define(Keila.Contacts.Import.ExcelCSV,
  separator: ";",
  escape: "\"",
  line_separator: "\r\n",
  moduledoc: false
)

defmodule Keila.Contacts.Import do
  @moduledoc false

  use Keila.Repo
  use KeilaWeb.Gettext
  alias Keila.Contacts.{Contact, ImportError}

  @batch_size 1000

  @doc """
  Imports csv file and create new `Contacts` on database.

  ## Options
    - `:notify` - pid used to send messages about upload progress
    - `:on_conflict`:
      - `:replace`: replace fields of existing contacts with non-empty cells from the CSV
      - `:merge`: like `:replace`, but the keys of the `data` field are merged into the existing `data`
      - `:ignore`: ignore contacts that already exists on database and will do nothing
    - `:allow_status_changes`:
      - `false` (default): rows with a status other than "active" are not imported
      - `true`: the status of new and existing contacts is set from the Status column
  """
  @spec import_csv(Keila.Projects.Project.id(), String.t(), Keyword.t()) ::
          :ok | {:error, String.t()}
  def import_csv(project_id, filename, opts) do
    notify_pid = Keyword.get(opts, :notify, self())

    opts =
      opts
      |> Keyword.put_new(:on_conflict, :replace)
      |> Keyword.put_new(:allow_status_changes, false)

    Repo.transaction(
      fn ->
        try do
          import_csv!(project_id, filename, notify_pid, opts)
        rescue
          e in NimbleCSV.ParseError ->
            Repo.rollback(e.message)

          e in Keila.Contacts.ImportError ->
            Repo.rollback(e.message)

          _e ->
            Repo.rollback(gettext("The file you provided could not be processed."))
        end
      end,
      timeout: :infinity,
      pool_timeout: :infinity
    )
    |> case do
      {:ok, :ok} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  defp import_csv!(project_id, filename, notify_pid, opts) do
    first_line = read_first_line!(filename)
    parser = determine_parser(first_line)
    row_function = build_row_function(parser, first_line, opts)

    lines = read_file_line_count!(filename)
    send(notify_pid, {:contacts_import_progress, 0, lines})

    File.stream!(filename)
    |> parser.parse_stream()
    |> Stream.map(row_function)
    |> Stream.with_index(2)
    |> Stream.reject(fn {params, _line} -> is_nil(params) end)
    |> Stream.each(&ensure_utf8!/1)
    |> Stream.chunk_every(@batch_size)
    |> Enum.reduce({%{}, 0}, fn rows, {processed_contacts, imported_rows} ->
      contacts = load_contacts(rows, project_id)
      actions = get_row_actions!(rows, contacts, project_id, opts)
      processed_contacts = ensure_no_duplicates!(rows, actions, contacts, processed_contacts)
      write_batch!(rows, actions, project_id)

      imported_rows = imported_rows + length(rows)
      send(notify_pid, {:contacts_import_progress, imported_rows, lines})
      {processed_contacts, imported_rows}
    end)

    :ok
  end

  defp read_first_line!(filename) do
    File.open!(filename, fn file ->
      IO.read(file, :line)
    end)
  end

  defp determine_parser(first_line) do
    cond do
      String.split(first_line, ";") |> Enum.count() >= 3 ->
        Keila.Contacts.Import.ExcelCSV

      true ->
        NimbleCSV.RFC4180
    end
  end

  defp build_row_function(parser, first_line, opts) do
    headers =
      first_line
      |> parser.parse_string(skip_headers: false)
      |> hd()

    columns =
      [
        email: find_header_column(headers, ~r{email.?(address)?}i),
        external_id: find_header_column(headers, ~r{external.?id}i),
        first_name: find_header_column(headers, ~r{first.?name}i),
        last_name: find_header_column(headers, ~r{last.?name}i),
        data: find_header_column(headers, ~r{data}i),
        status: find_header_column(headers, ~r{status}i)
      ]
      |> Enum.filter(fn {_key, column} -> not is_nil(column) end)

    allow_status_changes? = Keyword.fetch!(opts, :allow_status_changes)

    fn row ->
      params =
        columns
        |> Map.new(fn {key, column} -> {key, Enum.at(row, column)} end)
        |> Map.update(:data, nil, &update_data_param/1)

      cond do
        allow_status_changes? ->
          params
          |> normalize_status()
          |> remove_empty_fields()

        contact_not_active?(params) ->
          nil

        true ->
          params
          |> Map.delete(:status)
          |> remove_empty_fields()
      end
    end
  end

  defp find_header_column(headers, regex) do
    Enum.find_index(headers, fn column -> column =~ regex end)
  end

  defp update_data_param(data) when data not in [nil, ""] do
    case Jason.decode(data) do
      {:ok, data} when is_map(data) -> data
      _ -> data
    end
  end

  defp update_data_param(_), do: nil

  defp normalize_status(params = %{status: status}) when is_binary(status),
    do: %{params | status: status |> String.trim() |> String.downcase()}

  defp normalize_status(params), do: params

  # If the :status column is present, it must be "active"
  defp contact_not_active?(row)

  defp contact_not_active?(%{status: status}) when is_binary(status) do
    if status =~ ~r{active}i do
      false
    else
      true
    end
  end

  defp contact_not_active?(%{status: _}), do: false

  defp contact_not_active?(_), do: false

  # Empty fields are removed from the params, so that they never replace an existing value.
  defp remove_empty_fields(params) do
    Map.reject(params, fn {_key, value} -> empty_field?(value) end)
  end

  defp empty_field?(nil), do: true
  defp empty_field?(value) when is_binary(value), do: String.trim(value) == ""
  defp empty_field?(_value), do: false

  defp read_file_line_count!(filename) do
    File.stream!(filename)
    |> Enum.count()
    |> then(fn lines -> max(lines - 1, 0) end)
  end

  defp ensure_utf8!({params, line}) do
    if Enum.any?(params, fn {_key, value} -> invalid_utf8?(value) end) do
      raise ImportError.invalid_utf8(line)
    end
  end

  defp invalid_utf8?(value) when is_binary(value), do: not String.valid?(value)
  defp invalid_utf8?(_value), do: false

  defp load_contacts(rows, project_id) do
    emails = for {%{email: email}, _line} <- rows, do: String.trim(email)
    external_ids = for {%{external_id: external_id}, _line} <- rows, do: external_id

    contacts_by_email = load_contacts_by_email(Enum.uniq(emails), project_id)
    contacts_by_external_id = load_contacts_by_external_id(Enum.uniq(external_ids), project_id)

    Enum.uniq_by(contacts_by_email ++ contacts_by_external_id, & &1.id)
  end

  defp load_contacts_by_email([], _project_id), do: []

  defp load_contacts_by_email(emails, project_id) do
    values = Enum.map(emails, &%{email: &1})

    from(c in Contact,
      join: v in values(values, %{email: :string}),
      on: c.email == fragment("?::citext", v.email),
      where: c.project_id == ^project_id
    )
    |> Repo.all()
  end

  defp load_contacts_by_external_id([], _project_id), do: []

  defp load_contacts_by_external_id(external_ids, project_id) do
    values = Enum.map(external_ids, &%{external_id: &1})

    from(c in Contact,
      join: v in values(values, %{external_id: :string}),
      on: c.external_id == v.external_id,
      where: c.project_id == ^project_id
    )
    |> Repo.all()
  end

  defp get_row_actions!(rows, contacts, project_id, opts) do
    contacts_by_email = Map.new(contacts, &{normalize_email(&1.email), &1})
    contacts_by_external_id = contacts |> Map.new(&{&1.external_id, &1}) |> Map.delete(nil)

    Enum.map(rows, fn {params, line} ->
      contact = find_existing_contact(params, contacts_by_email, contacts_by_external_id)

      get_row_action!(params, line, contact, project_id, opts)
    end)
  end

  defp normalize_email(nil), do: nil
  defp normalize_email(email), do: email |> String.trim() |> String.downcase()

  defp find_existing_contact(params, contacts_by_email, contacts_by_external_id) do
    external_id = params[:external_id]
    email = normalize_email(params[:email])

    contact_by_external_id = contacts_by_external_id[external_id]
    contact_by_email = contacts_by_email[email]

    match_by_email? =
      is_nil(external_id) or
        (not is_nil(contact_by_email) and is_nil(contact_by_email.external_id))

    cond do
      contact_by_external_id -> contact_by_external_id
      match_by_email? -> contact_by_email
      true -> nil
    end
  end

  # Returns the action for a row:
  # - `{:insert, contact}` create a new contact
  # - `{:update, contact, changes}` update an existing contact
  # - `{:skip, contact}` no action is taken
  defp get_row_action!(params, line, contact, project_id, opts)

  defp get_row_action!(params, line, nil, project_id, _opts) do
    {:insert, create_contact!(params, line, project_id)}
  end

  defp get_row_action!(params, line, contact, _project_id, opts) do
    case Keyword.fetch!(opts, :on_conflict) do
      :ignore -> {:skip, contact}
      :replace -> get_replace_action!(contact, params, line)
      :merge -> get_merge_action!(contact, params, line)
    end
  end

  defp create_contact!(params, line, project_id) do
    params
    |> Contact.creation_changeset(project_id)
    |> Contact.update_status_changeset(params)
    |> Ecto.Changeset.apply_action(:insert)
    |> case do
      {:ok, contact} -> contact
      {:error, changeset} -> raise ImportError.invalid_row(changeset, line)
    end
  end

  defp get_replace_action!(contact, params, line) do
    params = without_identical_email(params, contact)

    changeset =
      contact
      |> Contact.update_changeset(params)
      |> Contact.update_status_changeset(params)

    cond do
      not changeset.valid? -> raise ImportError.invalid_row(changeset, line)
      changeset.changes == %{} -> {:skip, contact}
      true -> {:update, contact, changeset.changes}
    end
  end

  defp without_identical_email(params, contact) do
    if normalize_email(params[:email]) == normalize_email(contact.email) do
      Map.delete(params, :email)
    else
      params
    end
  end

  defp get_merge_action!(contact, params, line) do
    get_replace_action!(contact, merge_data(params, contact), line)
  end

  defp merge_data(params = %{data: data}, %Contact{data: existing_data})
       when is_map(data) and is_map(existing_data),
       do: %{params | data: Map.merge(existing_data, data)}

  defp merge_data(params, _contact), do: params

  # This function raises an error if a row has the email or external ID of an earlier row,
  # if two rows match the same existing contact, or if a row would be written with
  # the email of an existing contact that doesn't get a new email in this batch.
  defp ensure_no_duplicates!(rows, actions, contacts, processed_contacts) do
    contact_ids_with_new_email =
      MapSet.new(for {:update, contact, %{email: _new_email}} <- actions, do: contact.id)

    taken_emails =
      MapSet.new(
        for contact <- contacts,
            contact.id not in contact_ids_with_new_email,
            do: normalize_email(contact.email)
      )

    rows
    |> Enum.zip(actions)
    |> Enum.reduce(processed_contacts, fn {{params, line}, action}, processed_contacts ->
      keys = contact_keys(params, action)

      cond do
        other_line = Enum.find_value(keys, &processed_contacts[&1]) ->
          raise ImportError.duplicate_contact(params[:email], line, other_line)

        normalize_email(written_email(action)) in taken_emails ->
          raise ImportError.email_taken(params[:email], line)

        true ->
          Enum.reduce(keys, processed_contacts, &Map.put(&2, &1, line))
      end
    end)
  end

  defp contact_keys(params, action) do
    email = normalize_email(params[:email])
    external_id = params[:external_id]

    contact_id =
      case action do
        {:insert, _contact} -> nil
        {:update, contact, _changes} -> contact.id
        {:skip, contact} -> contact.id
      end

    for {key, value} <- [email: email, external_id: external_id, contact_id: contact_id],
        not is_nil(value) do
      {key, value}
    end
  end

  defp written_email({:insert, contact}), do: contact.email
  defp written_email({:update, _contact, changes}), do: changes[:email]
  defp written_email({:skip, _contact}), do: nil

  defp write_batch!(rows, actions, project_id) do
    contact_ids_with_new_email =
      for {:update, contact, %{email: _new_email}} <- actions, do: contact.id

    release_emails(contact_ids_with_new_email)

    inserts = for {:insert, contact} <- actions, do: contact
    new_contact_ids = insert_contacts(inserts, project_id)

    updates = for {:update, contact, changes} <- actions, do: {contact, changes}
    updated_contact_ids = update_contacts(updates, project_id)

    log_import_events(new_contact_ids ++ updated_contact_ids, updates)
  rescue
    e in Postgrex.Error ->
      {_params, first_line} = List.first(rows)
      {_params, last_line} = List.last(rows)

      reraise ImportError.database_error(e, first_line, last_line), __STACKTRACE__
  end

  # Sets the email of existing contacts whose email changes to a random string first, so that
  # another row of the same batch can reuse their old address without violating the
  # unique constraint.
  defp release_emails([]), do: :ok

  defp release_emails(contact_ids) do
    from(c in Contact,
      where: c.id in ^contact_ids,
      update: [set: [email: fragment("gen_random_uuid()::text")]]
    )
    |> Repo.update_all([])

    :ok
  end

  defp insert_contacts([], _project_id), do: []

  defp insert_contacts(contacts, project_id) do
    placeholders = %{project_id: project_id, now: DateTime.utc_now(:second)}

    entries =
      Enum.map(contacts, fn contact ->
        contact
        |> Map.take([:email, :external_id, :first_name, :last_name, :data, :status])
        |> Map.merge(%{
          project_id: {:placeholder, :project_id},
          inserted_at: {:placeholder, :now},
          updated_at: {:placeholder, :now}
        })
      end)

    {_count, contacts} =
      Repo.insert_all(Contact, entries, placeholders: placeholders, returning: [:id])

    Enum.map(contacts, & &1.id)
  end

  # This function groups the upserts by the fields that are changed so that each
  # group of upserts only replaces those changed fields.
  defp update_contacts(updates, project_id) do
    placeholders = %{project_id: project_id, now: DateTime.utc_now(:second)}

    updates
    |> Enum.group_by(fn {_contact, changes} -> Map.keys(changes) end)
    |> Enum.flat_map(fn {fields, updates} ->
      entries =
        Enum.map(updates, fn {contact, changes} ->
          %{
            id: contact.id,
            email: contact.email,
            project_id: {:placeholder, :project_id},
            inserted_at: {:placeholder, :now},
            updated_at: {:placeholder, :now}
          }
          |> Map.merge(changes)
        end)

      {_count, contacts} =
        Repo.insert_all(Contact, entries,
          placeholders: placeholders,
          conflict_target: :id,
          on_conflict: {:replace, [:updated_at | fields]},
          returning: [:id]
        )

      Enum.map(contacts, & &1.id)
    end)
  end

  defp log_import_events(contact_ids, updates) do
    import_events = Enum.map(contact_ids, &%{type: :import, contact_id: &1, data: %{}})

    status_change_events =
      for {contact, %{status: status}} <- updates do
        %{type: :status_change, contact_id: contact.id, data: %{"status" => to_string(status)}}
      end

    Keila.Tracking.log_events(import_events ++ status_change_events)
  end
end
