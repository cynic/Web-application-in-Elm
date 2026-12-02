defmodule CbcData.Files.Storage do
  @callback put(key :: String.t(), contents :: binary()) :: :ok | {:error, term()}
  @callback read(key :: String.t()) :: {:ok, binary()} | {:error, term()}
end

defmodule CbcData.Files.LocalDisk do
  @behaviour CbcData.Files.Storage

  @impl true
  def put(key, contents) do
    path = path(key)
    File.mkdir_p!(Path.dirname(path))
    File.write(path, contents)
  end

  @impl true
  def read(key) do
    File.read(path(key))
  end

  def path(key), do: Path.join(CbcData.Files.storage_root(), key)
end

defmodule CbcData.Files do
  @moduledoc """
  Disk-backed file metadata and attachments.

  The database stores metadata only; bytes live under `storage_root`.
  """

  alias CbcData.Audit
  alias CbcData.Files.Attachment
  alias CbcData.Files.LocalDisk
  alias CbcData.Files.StoredFile
  alias CbcData.Repo

  def storage_root do
    Application.get_env(:cbc_data, :storage_root) ||
      Path.expand("../../priv/uploads", __DIR__)
  end

  def store(contents, filename, opts \\ []) when is_binary(contents) do
    sha256 = :crypto.hash(:sha256, contents) |> Base.encode16(case: :lower)
    storage_key = storage_key(sha256)

    with :ok <- storage_adapter().put(storage_key, contents) do
      attrs = %{
        filename: filename,
        content_type: Keyword.get(opts, :content_type),
        byte_size: byte_size(contents),
        sha256: sha256,
        storage_key: storage_key,
        kind: Keyword.get(opts, :kind, "other"),
        caption: Keyword.get(opts, :caption),
        source_path: Keyword.get(opts, :source_path),
        drive_file_id: Keyword.get(opts, :drive_file_id)
      }

      case Repo.get_by(StoredFile, storage_key: storage_key) do
        %StoredFile{} = existing ->
          maybe_update_drive_metadata(existing, attrs, Keyword.get(opts, :audit, %{}))

        nil ->
          insert_stored_file(attrs, Keyword.get(opts, :audit, %{}))
      end
    end
  end

  def get(id) when is_integer(id), do: Repo.get(StoredFile, id)

  def get(id) when is_binary(id),
    do:
      Integer.parse(id)
      |> then(fn
        {id, ""} -> get(id)
        _ -> nil
      end)

  def get_by_drive_file_id(id) when is_binary(id),
    do: Repo.get_by(StoredFile, drive_file_id: id)

  def read(%StoredFile{storage_key: key}), do: storage_adapter().read(key)
  def read(key) when is_binary(key), do: storage_adapter().read(key)

  def append_attachments(owner, attachments, kind, audit \\ %{}) do
    attachments
    |> Enum.with_index()
    |> Enum.reduce_while({:ok, []}, fn {%{file: file}, index}, {:ok, acc} ->
      case attach(file, owner, kind, index, audit) do
        {:ok, attachment} -> {:cont, {:ok, [attachment | acc]}}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
    |> case do
      {:ok, attachments} -> {:ok, Enum.reverse(attachments)}
      error -> error
    end
  end

  def delete_if_orphaned(stored_file_id, audit \\ %{}) do
    import Ecto.Query, only: [from: 2]

    attachment_count =
      Repo.aggregate(
        from(attachment in Attachment, where: attachment.stored_file_id == ^stored_file_id),
        :count
      )

    if attachment_count == 0 do
      case Repo.get(StoredFile, stored_file_id) do
        nil ->
          :ok

        file ->
          path = LocalDisk.path(file.storage_key)
          Repo.delete(file)
          File.rm(path)

          Audit.record(
            audit
            |> Map.put_new(:source, "web")
            |> Map.put_new(:action, "delete")
            |> Map.put(:entity_type, "stored_file")
            |> Map.put(:entity_id, to_string(file.id))
          )

          :ok
      end
    else
      :ok
    end
  end

  def attach(%StoredFile{} = file, owner, kind, position \\ 0, audit \\ %{}) do
    attrs =
      owner
      |> Map.new()
      |> Map.merge(%{
        stored_file_id: file.id,
        kind: kind,
        position: position
      })

    Ecto.Multi.new()
    |> Ecto.Multi.insert(:attachment, Attachment.changeset(%Attachment{}, attrs))
    |> Audit.multi(
      :attachment,
      audit
      |> Map.put_new(:source, "web")
      |> Map.put_new(:action, "insert")
      |> Map.put(:entity_type, "attachment")
    )
    |> Repo.transaction()
    |> case do
      {:ok, %{attachment: attachment}} -> {:ok, attachment}
      {:error, _step, changeset, _changes} -> {:error, changeset}
    end
  end

  defp insert_stored_file(attrs, audit) do
    Ecto.Multi.new()
    |> Ecto.Multi.insert(:stored_file, StoredFile.changeset(%StoredFile{}, attrs))
    |> Audit.multi(
      :stored_file,
      audit
      |> Map.put_new(:source, "web")
      |> Map.put_new(:action, "insert")
      |> Map.put(:entity_type, "stored_file")
    )
    |> Repo.transaction()
    |> case do
      {:ok, %{stored_file: file}} -> {:ok, file}
      {:error, _step, changeset, _changes} -> {:error, changeset}
    end
  end

  defp maybe_update_drive_metadata(%StoredFile{} = file, attrs, audit) do
    update_attrs =
      [:drive_file_id, :caption, :source_path]
      |> Enum.reduce(%{}, fn key, acc ->
        value = Map.get(attrs, key)

        if is_nil(value) or Map.get(file, key) == value do
          acc
        else
          Map.put(acc, key, value)
        end
      end)

    if update_attrs == %{} do
      {:ok, file}
    else
      Ecto.Multi.new()
      |> Ecto.Multi.update(:stored_file, StoredFile.changeset(file, update_attrs))
      |> Audit.multi(
        :stored_file,
        audit
        |> Map.put_new(:source, "web")
        |> Map.put(:action, "update")
        |> Map.put(:entity_type, "stored_file")
      )
      |> Repo.transaction()
      |> case do
        {:ok, %{stored_file: updated}} -> {:ok, updated}
        {:error, _step, changeset, _changes} -> {:error, changeset}
      end
    end
  end

  defp storage_adapter do
    Application.get_env(:cbc_data, :storage_adapter, LocalDisk)
  end

  defp storage_key(sha256) do
    Path.join([
      String.slice(sha256, 0, 2),
      String.slice(sha256, 2, 2),
      sha256
    ])
  end
end
